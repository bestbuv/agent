#!/bin/bash

# Advanced Disk Cleaning Script for Home Directory
# Scans deeply, identifies files, optionally zips them, then cleans /Users/admini/

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
MAGENTA='\033[0;35m'
CYAN='\033[0;36m'
BOLD='\033[1m'
DIM='\033[2m'
NC='\033[0m' # No Color

# Verbose mode (default: enabled)
VERBOSE=${VERBOSE:-1}

# Progress tracking
PROGRESS_CURRENT=0
PROGRESS_TOTAL=0
PROGRESS_LAST_LINE=""

# Target home directory
HOME_DIR="/Users/admini"

# Verify home directory exists
if ! validate_directory "$HOME_DIR" "Initialization"; then
  log_error "Cannot proceed: Home directory validation failed"
  exit 1
fi

# Initialize logging
log_info "=== Disk Cleanup Script Started ==="
log_info "Session ID: $SESSION_ID"
log_info "Home Directory: $HOME_DIR"
log_info "Error Mode: $ERROR_MODE"
log_info "Verbose Mode: $VERBOSE"
log_info "Log File: $LOG_FILE"
log_info "Error Log: $ERROR_LOG"

# Temporary file to store scan results
SCAN_RESULTS="/tmp/disk_cleanup_scan_$$.txt"
ZIP_TARGET_DIR=""
METADATA_FILE=""
SESSION_ID=$(date +%Y%m%d_%H%M%S)

# Logging
LOG_DIR="${LOG_DIR:-$HOME_DIR/.disk-cleanup-logs}"
LOG_FILE="$LOG_DIR/cleanup_${SESSION_ID}.log"
ERROR_LOG="$LOG_DIR/errors_${SESSION_ID}.log"
mkdir -p "$LOG_DIR"

# Error tracking
ERROR_COUNT=0
WARNING_COUNT=0
FATAL_ERRORS=()

# Cleanup on exit
cleanup_on_exit() {
  rm -f "$SCAN_RESULTS"
  if [ $ERROR_COUNT -gt 0 ]; then
    echo -e "${RED}Script completed with $ERROR_COUNT error(s). Check logs: $LOG_FILE${NC}" >&2
  fi
}
trap cleanup_on_exit EXIT

cd "$HOME_DIR"

# Function to calculate directory size
get_size() {
  if [ -d "$1" ] || [ -f "$1" ]; then
    du -sh "$1" 2>/dev/null | cut -f1
  else
    echo "0B"
  fi
}

# Function to get file count
get_file_count() {
  if [ -d "$1" ]; then
    find "$1" -type f 2>/dev/null | wc -l | tr -d ' '
  else
    echo "0"
  fi
}

# Function to calculate total size of files
calculate_total_size() {
  local files="$1"
  local total=0
  while IFS= read -r file; do
    if [ -f "$file" ]; then
      size=$(stat -f%z "$file" 2>/dev/null || stat -c%s "$file" 2>/dev/null || echo 0)
      total=$((total + size))
    fi
  done <<< "$files"
  echo "$total"
}

# Function to clear current line
clear_line() {
  printf "\r\033[K"
}

# Function to update progress bar
update_progress() {
  local current=$1
  local total=$2
  local message="$3"
  local width=50
  
  if [ $total -eq 0 ]; then
    return
  fi
  
  local percent=$((current * 100 / total))
  local filled=$((current * width / total))
  local empty=$((width - filled))
  
  # Build progress bar
  local bar=""
  local i=0
  while [ $i -lt $filled ]; do
    bar="${bar}█"
    i=$((i + 1))
  done
  while [ $i -lt $width ]; do
    bar="${bar}░"
    i=$((i + 1))
  done
  
  # Update line in place
  printf "\r${CYAN}[${bar}]${NC} ${BOLD}%3d%%${NC} - ${message}" "$percent"
  
  if [ $current -eq $total ]; then
    echo ""
  fi
}

# Function to show spinner
show_spinner() {
  local pid=$1
  local message="$2"
  local spinstr='|/-\'
  local i=0
  
  while kill -0 $pid 2>/dev/null; do
    i=$(( (i+1) %4 ))
    printf "\r${CYAN}${spinstr:$i:1}${NC} ${message}"
    sleep 0.1
  done
  clear_line
}

# Logging functions
log_message() {
  local level="$1"
  shift
  local message="$*"
  local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
  echo "[$timestamp] [$level] $message" >> "$LOG_FILE"
}

log_error() {
  local message="$*"
  ERROR_COUNT=$((ERROR_COUNT + 1))
  local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
  echo "[$timestamp] [ERROR] $message" >> "$ERROR_LOG"
  echo "[$timestamp] [ERROR] $message" >> "$LOG_FILE"
  echo -e "${RED}${BOLD}[ERROR]${NC} ${RED}$message${NC}" >&2
}

log_warning() {
  local message="$*"
  WARNING_COUNT=$((WARNING_COUNT + 1))
  log_message "WARNING" "$message"
  echo -e "${YELLOW}${BOLD}[WARNING]${NC} ${YELLOW}$message${NC}" >&2
}

log_info() {
  local message="$*"
  log_message "INFO" "$message"
  if [ "$VERBOSE" -eq 1 ]; then
    echo -e "${BLUE}[INFO]${NC} $message"
  fi
}

log_debug() {
  local message="$*"
  log_message "DEBUG" "$message"
  if [ "$VERBOSE" -eq 1 ]; then
    echo -e "${DIM}[DEBUG]${NC} $message" >&2
  fi
}

log_success() {
  local message="$*"
  log_message "SUCCESS" "$message"
  echo -e "${GREEN}${BOLD}[SUCCESS]${NC} ${GREEN}$message${NC}"
}

# Error handling functions
handle_error() {
  local error_code=$?
  local context="$1"
  local message="$2"
  
  if [ $error_code -ne 0 ]; then
    local error_msg="Error in $context: $message (exit code: $error_code)"
    log_error "$error_msg"
    
    if [ "$ERROR_MODE" == "strict" ]; then
      FATAL_ERRORS+=("$error_msg")
      exit $error_code
    else
      log_warning "Continuing despite error in $context"
      return $error_code
    fi
  fi
  return 0
}

# Safe execution wrapper
safe_execute() {
  local context="$1"
  shift
  local command="$*"
  
  log_debug "Executing: $command (context: $context)"
  
  if [ "$VERBOSE" -eq 1 ]; then
    eval "$command" 2>&1 | while IFS= read -r line; do
      log_debug "$line"
    done
    local exit_code=${PIPESTATUS[0]}
  else
    eval "$command" >> "$LOG_FILE" 2>&1
    local exit_code=$?
  fi
  
  if [ $exit_code -ne 0 ]; then
    handle_error "$context" "Command failed: $command"
    return $exit_code
  fi
  
  return 0
}

# Validation functions
validate_directory() {
  local dir="$1"
  local context="$2"
  
  if [ -z "$dir" ]; then
    log_error "$context: Directory path is empty"
    return 1
  fi
  
  if [ ! -d "$dir" ]; then
    log_error "$context: Directory does not exist: $dir"
    return 1
  fi
  
  if [ ! -r "$dir" ]; then
    log_error "$context: Directory is not readable: $dir"
    return 1
  fi
  
  if [ ! -w "$(dirname "$dir")" ]; then
    log_warning "$context: Parent directory is not writable: $(dirname "$dir")"
  fi
  
  return 0
}

validate_file() {
  local file="$1"
  local context="$2"
  
  if [ -z "$file" ]; then
    log_error "$context: File path is empty"
    return 1
  fi
  
  if [ ! -f "$file" ] && [ ! -d "$file" ]; then
    log_error "$context: File does not exist: $file"
    return 1
  fi
  
  if [ -f "$file" ] && [ ! -r "$file" ]; then
    log_error "$context: File is not readable: $file"
    return 1
  fi
  
  return 0
}

validate_disk_space() {
  local target_dir="$1"
  local required_space_mb="${2:-1000}"  # Default 1GB
  
  if ! command -v df >/dev/null 2>&1; then
    log_warning "Cannot check disk space: df command not available"
    return 0
  fi
  
  local available_kb=$(df -k "$target_dir" 2>/dev/null | tail -1 | awk '{print $4}')
  local available_mb=$((available_kb / 1024))
  
  if [ $available_mb -lt $required_space_mb ]; then
    log_warning "Low disk space: ${available_mb}MB available, ${required_space_mb}MB recommended"
    return 1
  fi
  
  log_debug "Disk space check: ${available_mb}MB available"
  return 0
}

# Safe file/directory removal
safe_remove() {
  local target="$1"
  local context="$2"
  
  if [ -z "$target" ]; then
    log_error "$context: Target path is empty"
    return 1
  fi
  
  # Safety check: don't remove if path is too short or is root
  if [ ${#target} -lt 3 ] || [ "$target" == "/" ] || [ "$target" == "$HOME" ]; then
    log_error "$context: Safety check failed - refusing to remove: $target"
    return 1
  fi
  
  # Safety check: ensure we're within HOME_DIR
  if [[ ! "$target" == "$HOME_DIR"* ]]; then
    log_error "$context: Path outside home directory - refusing to remove: $target"
    return 1
  fi
  
  log_debug "$context: Removing $target"
  
  if [ -d "$target" ]; then
    if rm -rf "$target" 2>/dev/null; then
      log_debug "$context: Directory removed successfully"
      return 0
    else
      handle_error "$context" "Failed to remove directory: $target"
      return 1
    fi
  elif [ -f "$target" ]; then
    if rm -f "$target" 2>/dev/null; then
      log_debug "$context: File removed successfully"
      return 0
    else
      handle_error "$context" "Failed to remove file: $target"
      return 1
    fi
  else
    log_warning "$context: Target does not exist: $target"
    return 0  # Not an error if it doesn't exist
  fi
}

# Safe directory content cleaning (for Trash)
safe_clean_directory() {
  local target_dir="$1"
  local context="$2"
  
  if ! validate_directory "$target_dir" "$context"; then
    return 1
  fi
  
  log_debug "$context: Cleaning directory contents: $target_dir"
  
  # Safety check
  if [ ${#target_dir} -lt 3 ] || [ "$target_dir" == "/" ] || [ "$target_dir" == "$HOME" ]; then
    log_error "$context: Safety check failed - refusing to clean: $target_dir"
    return 1
  fi
  
  if find "$target_dir" -mindepth 1 -delete 2>/dev/null; then
    log_debug "$context: Directory contents cleaned successfully"
    return 0
  else
    handle_error "$context" "Failed to clean directory: $target_dir"
    return 1
  fi
}

# Function for verbose output
verbose() {
  if [ "$VERBOSE" -eq 1 ]; then
    echo -e "${DIM}[VERBOSE]${NC} $*" >&2
    log_debug "$*"
  fi
}

# Function for detailed output
detail() {
  if [ "$VERBOSE" -eq 1 ]; then
    echo -e "  ${BLUE}→${NC} $*"
    log_info "$*"
  fi
}

# Function to format bytes
format_bytes() {
  local bytes=$1
  if command -v numfmt >/dev/null 2>&1; then
    numfmt --to=iec-i --suffix=B $bytes 2>/dev/null || echo "${bytes}B"
  else
    # Fallback formatting using awk (more reliable than bc)
    if command -v awk >/dev/null 2>&1; then
      echo "$bytes" | awk '{
        if ($1 >= 1099511627776) printf "%.2fTB", $1/1099511627776
        else if ($1 >= 1073741824) printf "%.2fGB", $1/1073741824
        else if ($1 >= 1048576) printf "%.2fMB", $1/1048576
        else if ($1 >= 1024) printf "%.2fKB", $1/1024
        else printf "%dB", $1
      }'
    else
      # Simple fallback
      if [ $bytes -gt 1073741824 ]; then
        echo "$((bytes / 1073741824))GB"
      elif [ $bytes -gt 1048576 ]; then
        echo "$((bytes / 1048576))MB"
      elif [ $bytes -gt 1024 ]; then
        echo "$((bytes / 1024))KB"
      else
        echo "${bytes}B"
      fi
    fi
  fi
}

# Comprehensive scanning function
scan_for_cleanup() {
  echo -e "${CYAN}${BOLD}════════════════════════════════════════${NC}"
  echo -e "${CYAN}${BOLD}  Phase 1: Deep Scanning${NC}"
  echo -e "${CYAN}${BOLD}════════════════════════════════════════${NC}"
  echo ""
  verbose "Starting comprehensive scan of $HOME_DIR"
  echo -e "${YELLOW}Scanning for files to clean...${NC}"
  echo ""
  
  local total_size=0
  local total_files=0
  local category_count=0
  local total_categories=17  # Number of categories we scan
  
  # Clear previous results
  > "$SCAN_RESULTS"
  
  # Define scan categories with patterns
  declare -A CATEGORIES
  
  # Browser caches and data
  CATEGORIES["browser_caches"]="Browser Caches|$HOME_DIR/Library/Caches/com.apple.Safari|$HOME_DIR/Library/Caches/com.google.Chrome*|$HOME_DIR/Library/Caches/com.google.Chrome.helper*|$HOME_DIR/Library/Caches/com.mozilla.firefox*|$HOME_DIR/Library/Caches/com.operasoftware.Opera*|$HOME_DIR/Library/Caches/com.microsoft.edgemac*|$HOME_DIR/Library/Application Support/Google/Chrome/*/Service Worker|$HOME_DIR/Library/Application Support/Google/Chrome/*/GPUCache|$HOME_DIR/Library/Application Support/Google/Chrome/*/Code Cache|$HOME_DIR/Library/Application Support/Firefox/Profiles/*/cache2|$HOME_DIR/Library/Application Support/Firefox/Profiles/*/startupCache"
  
  # Browser history and databases
  CATEGORIES["browser_data"]="Browser Data|$HOME_DIR/Library/Safari/History.db*|$HOME_DIR/Library/Safari/LocalStorage|$HOME_DIR/Library/Safari/WebKit*|$HOME_DIR/Library/Application Support/Google/Chrome/*/History|$HOME_DIR/Library/Application Support/Google/Chrome/*/Cookies|$HOME_DIR/Library/Application Support/Firefox/Profiles/*/places.sqlite*"
  
  # Development caches
  CATEGORIES["dev_caches"]="Development Caches|$HOME_DIR/.npm|$HOME_DIR/.pnpm-store|$HOME_DIR/.yarn/cache|$HOME_DIR/.gradle/caches|$HOME_DIR/.m2/repository|$HOME_DIR/.cache|$HOME_DIR/Library/Caches/CocoaPods|$HOME_DIR/Library/Caches/Homebrew|$HOME_DIR/Library/Caches/pip|$HOME_DIR/Library/Caches/pipenv|$HOME_DIR/.pytest_cache|$HOME_DIR/.tox|$HOME_DIR/.coverage|$HOME_DIR/.docker|$HOME_DIR/Library/Containers/com.docker.docker/Data"
  
  # Xcode specific
  CATEGORIES["xcode"]="Xcode Files|$HOME_DIR/Library/Developer/Xcode/DerivedData|$HOME_DIR/Library/Developer/Xcode/Archives|$HOME_DIR/Library/Developer/Xcode/iOS DeviceSupport|$HOME_DIR/Library/Developer/Xcode/Products|$HOME_DIR/Library/Caches/com.apple.dt.Xcode|$HOME_DIR/Library/Caches/com.apple.dt.SourceControl"
  
  # System logs and diagnostics
  CATEGORIES["logs"]="Logs and Diagnostics|$HOME_DIR/Library/Logs|$HOME_DIR/Library/Application Support/CrashReporter|$HOME_DIR/Library/Logs/DiagnosticReports|$HOME_DIR/.npm/_logs"
  
  # Temporary files
  CATEGORIES["temp_files"]="Temporary Files|$HOME_DIR/.tmp|$HOME_DIR/tmp|$HOME_DIR/Library/Caches/TemporaryItems"
  
  # Trash
  CATEGORIES["trash"]="Trash|$HOME_DIR/.Trash|$HOME_DIR/.local/share/Trash"
  
  # Python caches
  CATEGORIES["python"]="Python Caches|__pycache__|*.pyc|*.pyo|*.pyd|.pytest_cache|.coverage|.tox"
  
  # Node.js and package manager files
  CATEGORIES["node"]="Node.js Files|node_modules|.npm|.pnpm-store|.yarn|package-lock.json|yarn.lock|pnpm-lock.yaml|.node_repl_history"
  
  # IDE and editor files
  CATEGORIES["ide"]="IDE Files|$HOME_DIR/.vscode/extensions|$HOME_DIR/.cursor/extensions|$HOME_DIR/.idea|$HOME_DIR/.AndroidStudio*|$HOME_DIR/Library/Application Support/Code/User/workspaceStorage|$HOME_DIR/Library/Application Support/Cursor/User/workspaceStorage"
  
  # Build artifacts
  CATEGORIES["build"]="Build Artifacts|build/|dist/|target/|out/|.next/|.nuxt/|.output/|.turbo/|.vercel/|.svelte-kit/|.angular/|.gradle/|.mvn/"
  
  # OS specific files
  CATEGORIES["os_files"]="OS Files|.DS_Store|.localized|.fseventsd|.Spotlight-V100|.TemporaryItems|.Trashes|.VolumeIcon.icns|Thumbs.db|desktop.ini"
  
  # Archive files
  CATEGORIES["archives"]="Archive Files|*.zip|*.tar.gz|*.tar|*.rar|*.7z|*.dmg|*.iso|*.gz|*.bz2|*.xz"
  
  # Log files
  CATEGORIES["log_files"]="Log Files|*.log|*.log.*|*.out|*.err"
  
  # Backup and swap files
  CATEGORIES["backups"]="Backup Files|*~|*.bak|*.backup|*.old|*.orig|*.swp|*.swo|*.tmp|*.temp"
  
  # Cache files
  CATEGORIES["cache_files"]="Cache Files|*.cache|*.cached|.cache/|.caches/"
  
  # Downloads folder (older files)
  CATEGORIES["downloads"]="Downloads|$HOME_DIR/Downloads/*.dmg|$HOME_DIR/Downloads/*.zip|$HOME_DIR/Downloads/*.tar.gz|$HOME_DIR/Downloads/*.pkg|$HOME_DIR/Downloads/*.deb|$HOME_DIR/Downloads/*.rpm"
  
  # Scan each category
  category_count=0
  for category_key in "${!CATEGORIES[@]}"; do
    category_count=$((category_count + 1))
    IFS='|' read -r category_name paths <<< "${CATEGORIES[$category_key]}"
    
    # Show progress
    update_progress $category_count $total_categories "Scanning: $category_name"
    verbose "Processing category: $category_name (key: $category_key)"
    
    local category_size=0
    local category_files=0
    local category_list=""
    
    # Process paths
    for path_pattern in $paths; do
      # Handle wildcard patterns
      if [[ "$path_pattern" == *"*"* ]]; then
        # Expand glob patterns
        verbose "  Expanding glob pattern: $path_pattern"
        for expanded_path in $path_pattern; do
          if [ -e "$expanded_path" ] || [ -d "$expanded_path" ] || [ -f "$expanded_path" ]; then
            if [ -d "$expanded_path" ]; then
              verbose "    Found directory: $expanded_path"
              local dir_size=$(du -sk "$expanded_path" 2>/dev/null | cut -f1 || echo 0)
              local dir_files=$(get_file_count "$expanded_path")
              category_size=$((category_size + dir_size * 1024))
              category_files=$((category_files + dir_files))
              echo "$category_key|$expanded_path|directory|$dir_size|$dir_files" >> "$SCAN_RESULTS"
              # Update progress with current file count
              printf "\r${CYAN}[%s]${NC} ${BOLD}%3d%%${NC} - Scanning: $category_name (${GREEN}$category_files${NC} items found)" \
                "$(printf '█%.0s' $(seq 1 $((category_count * 50 / total_categories))))$(printf '░%.0s' $(seq 1 $((50 - category_count * 50 / total_categories))))" \
                $((category_count * 100 / total_categories))
            elif [ -f "$expanded_path" ]; then
              verbose "    Found file: $expanded_path"
              local file_size=$(stat -f%z "$expanded_path" 2>/dev/null || stat -c%s "$expanded_path" 2>/dev/null || echo 0)
              category_size=$((category_size + file_size))
              category_files=$((category_files + 1))
              echo "$category_key|$expanded_path|file|$file_size|1" >> "$SCAN_RESULTS"
            fi
          fi
        done
      else
        # Handle file patterns (like *.log)
        if [[ "$path_pattern" == *"*"* ]] && [[ "$path_pattern" != "/"* ]]; then
          # Pattern-based search
          local pattern="${path_pattern##*/}"
          local search_dir="${path_pattern%/*}"
          if [ "$search_dir" == "$path_pattern" ]; then
            search_dir="$HOME_DIR"
          fi
          
          if [ -d "$search_dir" ]; then
            verbose "    Searching for pattern '$pattern' in $search_dir"
            local found_files=$(find "$search_dir" -type f -name "$pattern" -not -path "*/.*" 2>/dev/null | head -1000)
            if [ -n "$found_files" ]; then
              local files_size=$(calculate_total_size "$found_files")
              local files_count=$(echo "$found_files" | wc -l | tr -d ' ')
              verbose "    Found $files_count files matching pattern"
              category_size=$((category_size + files_size))
              category_files=$((category_files + files_count))
              echo "$category_key|$search_dir|pattern:$pattern|$files_size|$files_count" >> "$SCAN_RESULTS"
            fi
          fi
        elif [ -e "$path_pattern" ] || [ -d "$path_pattern" ] || [ -f "$path_pattern" ]; then
          if [ -d "$path_pattern" ]; then
            verbose "    Found directory: $path_pattern"
            local dir_size=$(du -sk "$path_pattern" 2>/dev/null | cut -f1 || echo 0)
            local dir_files=$(get_file_count "$path_pattern")
            category_size=$((category_size + dir_size * 1024))
            category_files=$((category_files + dir_files))
            echo "$category_key|$path_pattern|directory|$dir_size|$dir_files" >> "$SCAN_RESULTS"
          elif [ -f "$path_pattern" ]; then
            verbose "    Found file: $path_pattern"
            local file_size=$(stat -f%z "$path_pattern" 2>/dev/null || stat -c%s "$path_pattern" 2>/dev/null || echo 0)
            category_size=$((category_size + file_size))
            category_files=$((category_files + 1))
            echo "$category_key|$path_pattern|file|$file_size|1" >> "$SCAN_RESULTS"
          fi
        fi
      fi
    done
    
    # Deep pattern scanning for specific patterns
    case "$category_key" in
      "python")
        local pycache_dirs=$(find "$HOME_DIR" -type d -name "__pycache__" -not -path "*/.*" 2>/dev/null | head -100)
        if [ -n "$pycache_dirs" ]; then
          while IFS= read -r dir; do
            local dir_size=$(du -sk "$dir" 2>/dev/null | cut -f1 || echo 0)
            local dir_files=$(get_file_count "$dir")
            category_size=$((category_size + dir_size * 1024))
            category_files=$((category_files + dir_files))
            echo "$category_key|$dir|directory|$dir_size|$dir_files" >> "$SCAN_RESULTS"
          done <<< "$pycache_dirs"
        fi
        
        local pyc_files=$(find "$HOME_DIR" -type f -name "*.pyc" -not -path "*/.*" 2>/dev/null | head -1000)
        if [ -n "$pyc_files" ]; then
          local files_size=$(calculate_total_size "$pyc_files")
          local files_count=$(echo "$pyc_files" | wc -l | tr -d ' ')
          category_size=$((category_size + files_size))
          category_files=$((category_files + files_count))
          echo "$category_key|$HOME_DIR|pattern:*.pyc|$files_size|$files_count" >> "$SCAN_RESULTS"
        fi
        ;;
      "os_files")
        local dsstore_files=$(find "$HOME_DIR" -type f -name ".DS_Store" -not -path "*/.*" 2>/dev/null | head -1000)
        if [ -n "$dsstore_files" ]; then
          local files_size=$(calculate_total_size "$dsstore_files")
          local files_count=$(echo "$dsstore_files" | wc -l | tr -d ' ')
          category_size=$((category_size + files_size))
          category_files=$((category_files + files_count))
          echo "$category_key|$HOME_DIR|pattern:.DS_Store|$files_size|$files_count" >> "$SCAN_RESULTS"
        fi
        ;;
      "log_files")
        local log_files=$(find "$HOME_DIR" -type f \( -name "*.log" -o -name "*.log.*" -o -name "*.out" -o -name "*.err" \) -not -path "*/.*" -not -path "*/node_modules/*" 2>/dev/null | head -2000)
        if [ -n "$log_files" ]; then
          local files_size=$(calculate_total_size "$log_files")
          local files_count=$(echo "$log_files" | wc -l | tr -d ' ')
          category_size=$((category_size + files_size))
          category_files=$((category_files + files_count))
          echo "$category_key|$HOME_DIR|pattern:*.log|$files_size|$files_count" >> "$SCAN_RESULTS"
        fi
        ;;
      "backups")
        local backup_files=$(find "$HOME_DIR" -type f \( -name "*~" -o -name "*.bak" -o -name "*.backup" -o -name "*.old" -o -name "*.orig" -o -name "*.swp" -o -name "*.swo" \) -not -path "*/.*" -not -path "*/node_modules/*" 2>/dev/null | head -2000)
        if [ -n "$backup_files" ]; then
          local files_size=$(calculate_total_size "$backup_files")
          local files_count=$(echo "$backup_files" | wc -l | tr -d ' ')
          category_size=$((category_size + files_size))
          category_files=$((category_files + files_count))
          echo "$category_key|$HOME_DIR|pattern:backups|$files_size|$files_count" >> "$SCAN_RESULTS"
        fi
        ;;
      "archives")
        local archive_files=$(find "$HOME_DIR" -type f \( -name "*.zip" -o -name "*.tar.gz" -o -name "*.tar" -o -name "*.rar" -o -name "*.7z" -o -name "*.dmg" -o -name "*.iso" \) -not -path "*/.*" -not -path "*/node_modules/*" 2>/dev/null | head -1000)
        if [ -n "$archive_files" ]; then
          local files_size=$(calculate_total_size "$archive_files")
          local files_count=$(echo "$archive_files" | wc -l | tr -d ' ')
          category_size=$((category_size + files_size))
          category_files=$((category_files + files_count))
          echo "$category_key|$HOME_DIR|pattern:archives|$files_size|$files_count" >> "$SCAN_RESULTS"
        fi
        ;;
    esac
    
    if [ $category_size -gt 0 ]; then
      total_size=$((total_size + category_size))
      total_files=$((total_files + category_files))
      local size_str=$(format_bytes $category_size)
      detail "Found: $size_str in $category_files items"
      verbose "  Category total: $category_size bytes, $category_files items"
    else
      verbose "  No items found in this category"
    fi
  done
  
  clear_line
  echo ""
  echo -e "${GREEN}${BOLD}✓ Scan complete!${NC}"
  local total_size_str=$(format_bytes $total_size)
  echo -e "${CYAN}Total discovered:${NC} ${YELLOW}${BOLD}$total_size_str${NC} in ${YELLOW}${BOLD}$total_files${NC} files/directories"
  verbose "Scan results saved to: $SCAN_RESULTS"
  echo ""
  
  return 0
}

# Function to display scan results
display_scan_results() {
  echo ""
  echo -e "${CYAN}${BOLD}════════════════════════════════════════${NC}"
  echo -e "${CYAN}${BOLD}  Scan Results Summary${NC}"
  echo -e "${CYAN}${BOLD}════════════════════════════════════════${NC}"
  echo ""
  verbose "Displaying scan results summary"
  
  declare -A category_totals
  declare -A category_counts
  
  # Process scan results
  while IFS='|' read -r category path type size count; do
    if [ -n "$category" ] && [ -n "$size" ]; then
      category_totals[$category]=$((${category_totals[$category]:-0} + size))
      category_counts[$category]=$((${category_counts[$category]:-0} + count))
    fi
  done < "$SCAN_RESULTS"
  
  # Display by category
  local category_names=(
    "browser_caches:Browser Caches"
    "browser_data:Browser Data"
    "dev_caches:Development Caches"
    "xcode:Xcode Files"
    "logs:Logs and Diagnostics"
    "temp_files:Temporary Files"
    "trash:Trash"
    "python:Python Caches"
    "node:Node.js Files"
    "ide:IDE Files"
    "build:Build Artifacts"
    "os_files:OS Files"
    "archives:Archive Files"
    "log_files:Log Files"
    "backups:Backup Files"
    "cache_files:Cache Files"
    "downloads:Downloads"
  )
  
  local total_display_size=0
  local total_display_count=0
  
  for cat_info in "${category_names[@]}"; do
    IFS=':' read -r cat_key cat_name <<< "$cat_info"
    local cat_size=${category_totals[$cat_key]:-0}
    local cat_count=${category_counts[$cat_key]:-0}
    
    if [ $cat_size -gt 0 ]; then
      local size_str=$(format_bytes $cat_size)
      echo -e "${YELLOW}✗${NC} ${cat_name}: ${GREEN}$size_str${NC} (${cat_count} items)"
      total_display_size=$((total_display_size + cat_size))
      total_display_count=$((total_display_count + cat_count))
    fi
  done
  
  echo ""
  local total_str=$(format_bytes $total_display_size)
  echo -e "${MAGENTA}Total: $total_str in $total_display_count items${NC}"
  echo ""
}

# Function to record metadata entry
record_metadata_entry() {
  local category="$1"
  local path="$2"
  local type="$3"
  local size="$4"
  local count="$5"
  local zip_file="$6"
  
  if [ -z "$METADATA_FILE" ]; then
    return
  fi
  
  # Get file permissions and timestamps if possible
  local perms=""
  local mtime=""
  local owner=""
  
  if [ -e "$path" ]; then
    if [ "$type" == "directory" ]; then
      perms=$(stat -f "%OLp" "$path" 2>/dev/null || stat -c "%a" "$path" 2>/dev/null || echo "")
      mtime=$(stat -f "%Sm" -t "%Y-%m-%d %H:%M:%S" "$path" 2>/dev/null || stat -c "%y" "$path" 2>/dev/null || echo "")
      owner=$(stat -f "%Su:%Sg" "$path" 2>/dev/null || stat -c "%U:%G" "$path" 2>/dev/null || echo "")
    elif [ "$type" == "file" ]; then
      perms=$(stat -f "%OLp" "$path" 2>/dev/null || stat -c "%a" "$path" 2>/dev/null || echo "")
      mtime=$(stat -f "%Sm" -t "%Y-%m-%d %H:%M:%S" "$path" 2>/dev/null || stat -c "%y" "$path" 2>/dev/null || echo "")
      owner=$(stat -f "%Su:%Sg" "$path" 2>/dev/null || stat -c "%U:%G" "$path" 2>/dev/null || echo "")
    fi
  fi
  
  # Escape path for JSON (handle special characters)
  local escaped_path=$(echo "$path" | sed 's/\\/\\\\/g' | sed 's/"/\\"/g')
  local escaped_zip=$(echo "$zip_file" | sed 's/\\/\\\\/g' | sed 's/"/\\"/g')
  local escaped_perms=$(echo "$perms" | sed 's/"/\\"/g')
  local escaped_mtime=$(echo "$mtime" | sed 's/"/\\"/g')
  local escaped_owner=$(echo "$owner" | sed 's/"/\\"/g')
  
  # Append to metadata file (temporary file, we'll rebuild JSON at the end)
  local temp_metadata="${METADATA_FILE}.tmp"
  if [ ! -f "$temp_metadata" ]; then
    > "$temp_metadata"
  fi
  
  # Create single-line JSON for easier parsing
  cat >> "$temp_metadata" <<EOF
{"category":"$category","original_path":"$escaped_path","type":"$type","size_bytes":$size,"file_count":$count,"zip_archive":"$escaped_zip","permissions":"$escaped_perms","modified_time":"$escaped_mtime","owner":"$escaped_owner","deleted_at":"$(date -u +"%Y-%m-%d %H:%M:%S UTC")"}
EOF
}

# Function to create zip archive
create_zip_archive() {
  local category="$1"
  local category_name="$2"
  local target_dir="$3"
  local current_num=$4
  local total_num=$5
  
  local zip_name="${category}_${SESSION_ID}.zip"
  local zip_path="$target_dir/$zip_name"
  
  if [ -n "$current_num" ] && [ -n "$total_num" ]; then
    update_progress $current_num $total_num "Creating archive: $category_name"
  else
    echo -e "${BLUE}  Creating archive: $zip_name...${NC}"
  fi
  verbose "Archive path: $zip_path"
  
  # Collect files for this category and record metadata
  local files_to_zip=""
  local temp_file_list="/tmp/zip_files_${category}_$$.txt"
  > "$temp_file_list"
  
  while IFS='|' read -r cat path type size count; do
    if [ "$cat" == "$category" ]; then
      if [ "$type" == "directory" ] && [ -d "$path" ]; then
        files_to_zip="$files_to_zip $path"
        echo "$path|directory|$size|$count" >> "$temp_file_list"
        record_metadata_entry "$category" "$path" "directory" "$size" "$count" "$zip_name"
      elif [ "$type" == "file" ] && [ -f "$path" ]; then
        files_to_zip="$files_to_zip $path"
        echo "$path|file|$size|1" >> "$temp_file_list"
        record_metadata_entry "$category" "$path" "file" "$size" "1" "$zip_name"
      elif [[ "$type" == pattern:* ]]; then
        local pattern="${type#pattern:}"
        if [ -d "${path}" ] || [ "$path" == "$HOME_DIR" ]; then
          local found=$(find "$path" -type f -name "$pattern" -not -path "*/.*" 2>/dev/null | head -1000)
          if [ -n "$found" ]; then
            while IFS= read -r found_file; do
              if [ -f "$found_file" ]; then
                files_to_zip="$files_to_zip $found_file"
                local file_size=$(stat -f%z "$found_file" 2>/dev/null || stat -c%s "$found_file" 2>/dev/null || echo 0)
                echo "$found_file|file|$file_size|1" >> "$temp_file_list"
                record_metadata_entry "$category" "$found_file" "file" "$file_size" "1" "$zip_name"
              fi
            done <<< "$found"
          fi
        fi
      fi
    fi
  done < "$SCAN_RESULTS"
  
  if [ -z "$files_to_zip" ]; then
    echo -e "${YELLOW}    No files to archive for this category${NC}"
    rm -f "$temp_file_list"
    return 1
  fi
  
  # Create zip (limit to reasonable number of files to avoid command line limits)
  cd "$HOME_DIR"
  echo "$files_to_zip" | tr ' ' '\n' | head -500 | xargs zip -q -r "$zip_path" 2>/dev/null || {
    # Alternative method for large file sets
    local temp_list="/tmp/zip_list_$$.txt"
    echo "$files_to_zip" | tr ' ' '\n' | head -500 > "$temp_list"
    while IFS= read -r item; do
      if [ -e "$item" ]; then
        zip -q -r "$zip_path" "$item" 2>/dev/null || true
      fi
    done < "$temp_list"
    rm -f "$temp_list"
  }
  
  rm -f "$temp_file_list"
  
  if [ -f "$zip_path" ]; then
    local zip_size=$(get_size "$zip_path")
    if [ -n "$current_num" ] && [ -n "$total_num" ]; then
      clear_line
    fi
    detail "✓ Created: $zip_name ($zip_size)"
    verbose "  Archive contains files from category: $category_name"
    return 0
  else
    if [ -n "$current_num" ] && [ -n "$total_num" ]; then
      clear_line
    fi
    echo -e "${RED}    ✗ Failed to create archive${NC}"
    verbose "  Error creating zip file: $zip_path"
    return 1
  fi
}

# Function to zip all categories
zip_all_categories() {
  local target_dir="$1"
  
  echo ""
  echo -e "${CYAN}${BOLD}════════════════════════════════════════${NC}"
  echo -e "${CYAN}${BOLD}  Phase 2: Creating Archives${NC}"
  echo -e "${CYAN}${BOLD}════════════════════════════════════════${NC}"
  echo ""
  verbose "Target archive directory: $target_dir"
  echo -e "${YELLOW}Creating zip archives...${NC}"
  echo ""
  
  # Get unique categories
  local categories=$(cut -d'|' -f1 "$SCAN_RESULTS" | sort -u)
  
  local category_names=(
    "browser_caches:Browser Caches"
    "browser_data:Browser Data"
    "dev_caches:Development Caches"
    "xcode:Xcode Files"
    "logs:Logs and Diagnostics"
    "temp_files:Temporary Files"
    "trash:Trash"
    "python:Python Caches"
    "node:Node.js Files"
    "ide:IDE Files"
    "build:Build Artifacts"
    "os_files:OS Files"
    "archives:Archive Files"
    "log_files:Log Files"
    "backups:Backup Files"
    "cache_files:Cache Files"
    "downloads:Downloads"
  )
  
  # Count categories with items
  local total_categories=0
  for cat_info in "${category_names[@]}"; do
    IFS=':' read -r cat_key cat_name <<< "$cat_info"
    if grep -q "^$cat_key|" "$SCAN_RESULTS"; then
      total_categories=$((total_categories + 1))
    fi
  done
  
  verbose "Total categories to archive: $total_categories"
  
  local current=0
  for cat_info in "${category_names[@]}"; do
    IFS=':' read -r cat_key cat_name <<< "$cat_info"
    # Check if category has items
    if grep -q "^$cat_key|" "$SCAN_RESULTS"; then
      current=$((current + 1))
      create_zip_archive "$cat_key" "$cat_name" "$target_dir" "$current" "$total_categories"
    fi
  done
  
  clear_line
  echo ""
  echo -e "${GREEN}${BOLD}✓ Archiving complete!${NC}"
  verbose "All archives created in: $target_dir"
  echo ""
}

# Function to create undo script
create_undo_script() {
  local undo_script="$1"
  local metadata_file="$2"
  local archive_dir="$3"
  
  cat > "$undo_script" <<'UNDO_EOF'
#!/bin/bash

# Undo script for disk cleanup
# Restores files and directories from zip archives

set -e

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

METADATA_FILE="METADATA_PLACEHOLDER"
ARCHIVE_DIR="ARCHIVE_PLACEHOLDER"

if [ ! -f "$METADATA_FILE" ]; then
  echo -e "${RED}Error: Metadata file not found: $METADATA_FILE${NC}"
  exit 1
fi

# Function to parse JSON (simple extraction)
extract_json_value() {
  local json="$1"
  local key="$2"
  echo "$json" | grep -o "\"$key\":\"[^\"]*\"" | cut -d'"' -f4
}

# Function to restore item from zip
restore_item() {
  local original_path="$1"
  local zip_file="$2"
  local item_type="$3"
  local perms="$4"
  
  if [ -z "$zip_file" ] || [ ! -f "$ARCHIVE_DIR/$zip_file" ]; then
    echo -e "${YELLOW}  Warning: No archive found for $original_path${NC}"
    return 1
  fi
  
  # Extract from zip
  local zip_path="$ARCHIVE_DIR/$zip_file"
  local extract_dir=$(dirname "$original_path")
  
  # Create parent directory if needed
  mkdir -p "$extract_dir"
  
  # Extract the specific file/directory
  if [ "$item_type" == "directory" ]; then
    # Extract directory
    local dir_name=$(basename "$original_path")
    cd "$extract_dir"
    unzip -q -o "$zip_path" "${original_path#$HOME_DIR/}/*" 2>/dev/null || {
      # Try alternative path format
      unzip -q -o "$zip_path" "${original_path#/}/*" 2>/dev/null || true
    }
    # Restore permissions if available
    if [ -n "$perms" ] && [ -d "$original_path" ]; then
      chmod "$perms" "$original_path" 2>/dev/null || true
    fi
  else
    # Extract file
    local file_name=$(basename "$original_path")
    cd "$extract_dir"
    unzip -q -o "$zip_path" "${original_path#$HOME_DIR/}" 2>/dev/null || {
      # Try alternative path format
      unzip -q -o "$zip_path" "${original_path#/}" 2>/dev/null || true
    }
    # Restore permissions if available
    if [ -n "$perms" ] && [ -f "$original_path" ]; then
      chmod "$perms" "$original_path" 2>/dev/null || true
    fi
  fi
  
  return 0
}

# Main undo function
undo_cleanup() {
  local target_path="$1"
  
  echo -e "${CYAN}========================================${NC}"
  echo -e "${CYAN}  Disk Cleanup Undo Script${NC}"
  echo -e "${CYAN}========================================${NC}"
  echo ""
  
  if [ -z "$target_path" ]; then
    echo -e "${YELLOW}Usage: $0 [path_to_restore]${NC}"
    echo ""
    echo -e "${BLUE}Available items to restore:${NC}"
    echo ""
    
    # List all items (parse JSON)
    local count=0
    # Use a simple JSON parser or extract items
    while IFS= read -r line; do
      if [[ "$line" =~ \"original_path\":\"([^\"]+)\" ]]; then
        local path="${BASH_REMATCH[1]}"
        local category=""
        local zip=""
        
        # Extract category and zip from the same JSON object
        if [[ "$line" =~ \"category\":\"([^\"]+)\" ]]; then
          category="${BASH_REMATCH[1]}"
        fi
        if [[ "$line" =~ \"zip_archive\":\"([^\"]+)\" ]]; then
          zip="${BASH_REMATCH[1]}"
        fi
        
        # Try to get from surrounding context
        if [ -z "$category" ] || [ -z "$zip" ]; then
          # Read a few lines around for context
          local context=$(grep -A 5 -B 5 "\"original_path\":\"$path\"" "$METADATA_FILE" 2>/dev/null | head -10)
          if [ -z "$category" ] && [[ "$context" =~ \"category\":\"([^\"]+)\" ]]; then
            category="${BASH_REMATCH[1]}"
          fi
          if [ -z "$zip" ] && [[ "$context" =~ \"zip_archive\":\"([^\"]+)\" ]]; then
            zip="${BASH_REMATCH[1]}"
          fi
        fi
        
        count=$((count + 1))
        printf "%3d. %s\n" "$count" "$path"
        [ -n "$category" ] && echo "     Category: $category"
        [ -n "$zip" ] && echo "     Archive: $zip"
        echo ""
      fi
    done < <(grep "original_path" "$METADATA_FILE")
    
    echo ""
    echo -e "${YELLOW}To restore a specific item, run:${NC}"
    echo -e "  $0 <path_to_restore>"
    echo ""
    echo -e "${YELLOW}To restore all items, run:${NC}"
    echo -e "  $0 --all"
    echo ""
    return 0
  fi
  
  if [ "$target_path" == "--all" ]; then
    echo -e "${RED}WARNING: This will restore ALL deleted items!${NC}"
    read -p "$(echo -e ${YELLOW}Continue? [y/N]: ${NC})" -n 1 -r
    echo ""
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
      echo -e "${RED}Cancelled.${NC}"
      return 0
    fi
    
    local restored=0
    local failed=0
    
    # Parse JSON and restore each item
    while IFS= read -r line; do
      if [[ "$line" =~ \"original_path\":\"([^\"]+)\" ]]; then
        local path="${BASH_REMATCH[1]}"
        local zip=""
        local type=""
        local perms=""
        
        # Get context for this item
        local context=$(grep -A 10 "\"original_path\":\"$path\"" "$METADATA_FILE" 2>/dev/null | head -10)
        
        if [[ "$context" =~ \"zip_archive\":\"([^\"]+)\" ]]; then
          zip="${BASH_REMATCH[1]}"
        fi
        if [[ "$context" =~ \"type\":\"([^\"]+)\" ]]; then
          type="${BASH_REMATCH[1]}"
        fi
        if [[ "$context" =~ \"permissions\":\"([^\"]+)\" ]]; then
          perms="${BASH_REMATCH[1]}"
        fi
        
        if [ -n "$path" ]; then
          echo -e "${BLUE}Restoring: $path${NC}"
          if restore_item "$path" "$zip" "$type" "$perms"; then
            echo -e "${GREEN}  ✓ Restored${NC}"
            restored=$((restored + 1))
          else
            echo -e "${RED}  ✗ Failed${NC}"
            failed=$((failed + 1))
          fi
        fi
      fi
    done < <(grep "original_path" "$METADATA_FILE")
    
    echo ""
    echo -e "${GREEN}Restored: $restored items${NC}"
    if [ $failed -gt 0 ]; then
      echo -e "${YELLOW}Failed: $failed items${NC}"
    fi
    return 0
  fi
  
  # Restore specific path
  echo -e "${YELLOW}Searching for: $target_path${NC}"
  echo ""
  
  local found=false
  while IFS= read -r line; do
    if [[ "$line" =~ \"original_path\":\"([^\"]+)\" ]]; then
      local path="${BASH_REMATCH[1]}"
      
      # Check if path matches (exact or contains)
      if [ "$path" == "$target_path" ] || [[ "$path" == "$target_path"/* ]] || [[ "$target_path" == "$path"/* ]]; then
        found=true
        local zip=""
        local type=""
        local perms=""
        local category=""
        
        # Get context for this item
        local context=$(grep -A 10 "\"original_path\":\"$path\"" "$METADATA_FILE" 2>/dev/null | head -10)
        
        if [[ "$context" =~ \"zip_archive\":\"([^\"]+)\" ]]; then
          zip="${BASH_REMATCH[1]}"
        fi
        if [[ "$context" =~ \"type\":\"([^\"]+)\" ]]; then
          type="${BASH_REMATCH[1]}"
        fi
        if [[ "$context" =~ \"permissions\":\"([^\"]+)\" ]]; then
          perms="${BASH_REMATCH[1]}"
        fi
        if [[ "$context" =~ \"category\":\"([^\"]+)\" ]]; then
          category="${BASH_REMATCH[1]}"
        fi
        
        echo -e "${BLUE}Found: $path${NC}"
        echo -e "  Category: $category"
        echo -e "  Type: $type"
        echo -e "  Archive: $zip"
        echo ""
        
        read -p "$(echo -e ${YELLOW}Restore this item? [y/N]: ${NC})" -n 1 -r
        echo ""
        
        if [[ $REPLY =~ ^[Yy]$ ]]; then
          if restore_item "$path" "$zip" "$type" "$perms"; then
            echo -e "${GREEN}✓ Successfully restored: $path${NC}"
          else
            echo -e "${RED}✗ Failed to restore: $path${NC}"
          fi
        else
          echo -e "${YELLOW}Cancelled.${NC}"
        fi
        return 0
      fi
    fi
  done < <(grep "original_path" "$METADATA_FILE")
  
  if [ "$found" == false ]; then
    echo -e "${RED}Item not found in metadata: $target_path${NC}"
    echo -e "${YELLOW}Run without arguments to see available items.${NC}"
    return 1
  fi
}

# Execute undo
undo_cleanup "$@"
UNDO_EOF

  # Replace placeholders
  sed -i '' "s|METADATA_PLACEHOLDER|$metadata_file|g" "$undo_script" 2>/dev/null || \
  sed -i "s|METADATA_PLACEHOLDER|$metadata_file|g" "$undo_script" 2>/dev/null || true

  sed -i '' "s|ARCHIVE_PLACEHOLDER|$archive_dir|g" "$undo_script" 2>/dev/null || \
  sed -i "s|ARCHIVE_PLACEHOLDER|$archive_dir|g" "$undo_script" 2>/dev/null || true
}

# Function to perform cleanup
perform_cleanup() {
  echo ""
  echo -e "${CYAN}${BOLD}════════════════════════════════════════${NC}"
  echo -e "${CYAN}${BOLD}  Phase 3: Cleanup${NC}"
  echo -e "${CYAN}${BOLD}════════════════════════════════════════${NC}"
  echo ""
  verbose "Starting cleanup process"
  echo -e "${YELLOW}Removing files and directories...${NC}"
  echo ""
  
  # Count total items to process
  local total_items=$(wc -l < "$SCAN_RESULTS" | tr -d ' ')
  local current_item=0
  verbose "Total items to process: $total_items"
  
  # Process each item in scan results
  while IFS='|' read -r category path type size count; do
    current_item=$((current_item + 1))
    
    # Update progress every 10 items or for important operations
    if [ $((current_item % 10)) -eq 0 ] || [ "$type" == "directory" ]; then
      update_progress $current_item $total_items "Processing: $(basename "$path")"
    fi
    if [ -z "$category" ] || [ -z "$path" ]; then
      continue
    fi
    
    local desc="${category//_/ }"
    desc="$(echo $desc | sed 's/\b\(.\)/\u\1/g')"
    
    # Record metadata if not already recorded (for items not in zip)
    if [ -n "$METADATA_FILE" ] && ! grep -q "\"original_path\": \"$path\"" "$METADATA_FILE" 2>/dev/null; then
      record_metadata_entry "$category" "$path" "$type" "$size" "$count" ""
    fi
    
    if [ "$type" == "directory" ] && [ -d "$path" ]; then
      # Special handling for Trash
      if [[ "$path" == *".Trash"* ]] || [[ "$path" == *"Trash"* ]]; then
        local size_str=$(get_size "$path")
        verbose "Cleaning Trash: $path ($size_str)"
        detail "Cleaning: $desc ($size_str)"
        if safe_clean_directory "$path" "Trash cleanup"; then
          verbose "  Trash cleaned successfully"
        else
          log_warning "  Trash cleanup had issues (may be partially cleaned)"
        fi
      else
        local size_str=$(get_size "$path")
        verbose "Removing directory: $path ($size_str, $count files)"
        detail "Removing: $desc ($size_str)"
        if safe_remove "$path" "Directory removal"; then
          verbose "  Directory removed successfully"
        else
          log_warning "  Directory removal had issues"
        fi
      fi
    elif [ "$type" == "file" ] && [ -f "$path" ]; then
      local size_str=$(format_bytes $size)
      verbose "Removing file: $path ($size_str)"
      detail "Removing: $desc ($size_str)"
      if safe_remove "$path" "File removal"; then
        verbose "  File removed successfully"
      else
        log_warning "  File removal had issues"
      fi
    elif [[ "$type" == pattern:* ]]; then
      local pattern="${type#pattern:}"
      if [ -d "$path" ] || [ "$path" == "$HOME_DIR" ]; then
        verbose "Searching for pattern: $pattern in $path"
        local found=$(find "$path" -type f -name "$pattern" -not -path "*/.*" 2>/dev/null | head -1000)
        if [ -n "$found" ]; then
          local files_count=$(echo "$found" | wc -l | tr -d ' ')
          verbose "Found $files_count files matching pattern: $pattern"
          detail "Removing: $files_count files matching $pattern"
          # Record each file before deletion
          if [ -n "$METADATA_FILE" ]; then
            verbose "Recording metadata for pattern-matched files"
            while IFS= read -r found_file; do
              if [ -f "$found_file" ] && ! grep -q "\"original_path\": \"$found_file\"" "$METADATA_FILE" 2>/dev/null; then
                local file_size=$(stat -f%z "$found_file" 2>/dev/null || stat -c%s "$found_file" 2>/dev/null || echo 0)
                record_metadata_entry "$category" "$found_file" "file" "$file_size" "1" ""
              fi
            done <<< "$found"
          fi
          # Remove files safely
          while IFS= read -r found_file; do
            if [ -f "$found_file" ]; then
              safe_remove "$found_file" "Pattern file removal" || true
            fi
          done <<< "$found"
          verbose "  Pattern files removal completed"
        fi
      fi
    fi
  done < "$SCAN_RESULTS"
  
  clear_line
  echo ""
  
  # Additional cleanup for patterns
  echo -e "${YELLOW}Cleaning additional patterns...${NC}"
  verbose "Processing additional cleanup patterns"
  
  # Python __pycache__ directories
  verbose "Searching for Python __pycache__ directories"
  local pycache_count=0
  find "$HOME_DIR" -type d -name "__pycache__" -not -path "*/.*" 2>/dev/null | while read -r dir; do
    if [ -d "$dir" ]; then
      pycache_count=$((pycache_count + 1))
      if [ -n "$METADATA_FILE" ]; then
        local dir_size=$(du -sk "$dir" 2>/dev/null | cut -f1 || echo 0)
        local dir_count=$(get_file_count "$dir")
        record_metadata_entry "python" "$dir" "directory" "$((dir_size * 1024))" "$dir_count" ""
      fi
      verbose "  Removing: $dir"
      safe_remove "$dir" "Python cache removal" || true
    fi
  done
  if [ $pycache_count -gt 0 ]; then
    detail "Removed $pycache_count __pycache__ directories"
  fi
  
  # .DS_Store files
  verbose "Searching for .DS_Store files"
  local dsstore_count=0
  find "$HOME_DIR" -type f -name ".DS_Store" -not -path "*/.*" 2>/dev/null | while read -r file; do
    if [ -f "$file" ]; then
      dsstore_count=$((dsstore_count + 1))
      if [ -n "$METADATA_FILE" ] && ! grep -q "\"original_path\": \"$file\"" "$METADATA_FILE" 2>/dev/null; then
        local file_size=$(stat -f%z "$file" 2>/dev/null || stat -c%s "$file" 2>/dev/null || echo 0)
        record_metadata_entry "os_files" "$file" "file" "$file_size" "1" ""
      fi
      safe_remove "$file" "DS_Store removal" || true
    fi
  done
  if [ $dsstore_count -gt 0 ]; then
    detail "Removed $dsstore_count .DS_Store files"
  fi
  
  echo ""
  echo -e "${GREEN}${BOLD}════════════════════════════════════════${NC}"
  echo -e "${GREEN}${BOLD}  ✓ Cleanup completed!${NC}"
  echo -e "${GREEN}${BOLD}════════════════════════════════════════${NC}"
  verbose "Cleanup process finished. Processed $current_item items."
}

# Main execution
echo -e "${BLUE}${BOLD}╔════════════════════════════════════════╗${NC}"
echo -e "${BLUE}${BOLD}║  Advanced Disk Cleaning Script        ║${NC}"
echo -e "${BLUE}${BOLD}╚════════════════════════════════════════╝${NC}"
echo ""
echo -e "${MAGENTA}${BOLD}Target Directory:${NC} ${CYAN}$HOME_DIR${NC}"
echo -e "${MAGENTA}${BOLD}Session ID:${NC} ${CYAN}$SESSION_ID${NC}"
echo -e "${MAGENTA}${BOLD}Verbose Mode:${NC} ${GREEN}Enabled${NC}"
echo ""

# Calculate total size before cleaning
echo -e "${YELLOW}${BOLD}Calculating initial disk usage...${NC}"
verbose "Running du -sh on $HOME_DIR"
BEFORE_SIZE=$(du -sh "$HOME_DIR" 2>/dev/null | cut -f1)
echo -e "${CYAN}Current home directory size:${NC} ${GREEN}${BOLD}$BEFORE_SIZE${NC}"
verbose "Initial size: $BEFORE_SIZE"
echo ""

# Scan for files
scan_for_cleanup

# Display results
display_scan_results

# Check if anything was found
if [ ! -s "$SCAN_RESULTS" ]; then
  echo -e "${GREEN}No items found to clean!${NC}"
  exit 0
fi

# Ask about zipping
echo -e "${YELLOW}Would you like to create zip archives before deleting?${NC}"
read -p "$(echo -e ${CYAN}Create zip archives? [y/N]: ${NC})" -n 1 -r
echo ""

if [[ $REPLY =~ ^[Yy]$ ]]; then
  # Get target directory for zips
  echo ""
  read -p "$(echo -e ${CYAN}Enter target directory for zip files [default: $HOME_DIR/disk-cleanup-archives]: ${NC})" ZIP_TARGET_DIR
  if [ -z "$ZIP_TARGET_DIR" ]; then
    ZIP_TARGET_DIR="$HOME_DIR/disk-cleanup-archives"
  fi
  
  # Expand ~ and resolve path
  ZIP_TARGET_DIR="${ZIP_TARGET_DIR/#\~/$HOME}"
  ZIP_TARGET_DIR=$(cd "$(dirname "$ZIP_TARGET_DIR")" 2>/dev/null && pwd)/$(basename "$ZIP_TARGET_DIR") 2>/dev/null || echo "$ZIP_TARGET_DIR"
  
  # Create target directory
  mkdir -p "$ZIP_TARGET_DIR"
  
  if [ ! -d "$ZIP_TARGET_DIR" ]; then
    echo -e "${RED}Error: Cannot create target directory: $ZIP_TARGET_DIR${NC}"
    exit 1
  fi
  
  # Initialize metadata file
  METADATA_FILE="$ZIP_TARGET_DIR/cleanup_metadata_${SESSION_ID}.json"
  local temp_metadata="${METADATA_FILE}.tmp"
  > "$temp_metadata"
  
  echo -e "${GREEN}Target directory: $ZIP_TARGET_DIR${NC}"
  echo -e "${BLUE}Metadata file: $METADATA_FILE${NC}"
  zip_all_categories "$ZIP_TARGET_DIR"
  
  # Build final JSON from temp file
  if [ -f "$temp_metadata" ] && [ -s "$temp_metadata" ]; then
    # Convert JSONL to JSON array
    cat > "$METADATA_FILE" <<METADATA_HEAD
{
  "session_id": "$SESSION_ID",
  "timestamp": "$(date -u +"%Y-%m-%d %H:%M:%S UTC")",
  "home_directory": "$HOME_DIR",
  "archive_directory": "$ZIP_TARGET_DIR",
  "items": [
METADATA_HEAD
    
    # Add items with commas between them
    local first=true
    while IFS= read -r line; do
      if [ -n "$line" ]; then
        if [ "$first" == true ]; then
          first=false
        else
          echo "," >> "$METADATA_FILE"
        fi
        # Format JSON with proper indentation
        echo "$line" | sed 's/{/{\n      /g' | sed 's/,/,\n      /g' | sed 's/}/\n    }/g' | sed 's/^/    /' >> "$METADATA_FILE" || {
          # Simple fallback - just indent
          echo "    $line" >> "$METADATA_FILE"
        }
      fi
    done < "$temp_metadata"
    
    cat >> "$METADATA_FILE" <<METADATA_TAIL
  ]
}
METADATA_TAIL
    
    rm -f "$temp_metadata"
  else
    # Empty metadata
    cat > "$METADATA_FILE" <<METADATA_EMPTY
{
  "session_id": "$SESSION_ID",
  "timestamp": "$(date -u +"%Y-%m-%d %H:%M:%S UTC")",
  "home_directory": "$HOME_DIR",
  "archive_directory": "$ZIP_TARGET_DIR",
  "items": []
}
METADATA_EMPTY
  fi
  
  # Create undo script
  UNDO_SCRIPT="$ZIP_TARGET_DIR/undo_cleanup_${SESSION_ID}.sh"
  create_undo_script "$UNDO_SCRIPT" "$METADATA_FILE" "$ZIP_TARGET_DIR"
  chmod +x "$UNDO_SCRIPT"
  echo ""
  echo -e "${GREEN}Undo script created: $UNDO_SCRIPT${NC}"
fi

# Final confirmation
echo ""
echo -e "${RED}WARNING:${NC} This will delete files from your home directory!"
echo -e "${YELLOW}Make sure you have backups of important data.${NC}"
echo ""

read -p "$(echo -e ${YELLOW}Continue with cleanup? [y/N]: ${NC})" -n 1 -r
echo ""

if [[ ! $REPLY =~ ^[Yy]$ ]]; then
  echo -e "${RED}Cancelled.${NC}"
  exit 0
fi

# Perform cleanup
perform_cleanup

# Calculate size after cleaning
echo ""
echo -e "${CYAN}${BOLD}════════════════════════════════════════${NC}"
echo -e "${CYAN}${BOLD}  Final Summary${NC}"
echo -e "${CYAN}${BOLD}════════════════════════════════════════${NC}"
echo ""
echo -e "${YELLOW}${BOLD}Calculating disk usage after cleaning...${NC}"
verbose "Running final du -sh on $HOME_DIR"
AFTER_SIZE=$(du -sh "$HOME_DIR" 2>/dev/null | cut -f1)
echo -e "${CYAN}Home directory size after cleanup:${NC} ${GREEN}${BOLD}$AFTER_SIZE${NC}"
verbose "Final size: $AFTER_SIZE"

# Calculate space saved (approximate)
if [ -n "$BEFORE_SIZE" ] && [ -n "$AFTER_SIZE" ]; then
  echo ""
  echo -e "${GREEN}${BOLD}Space freed:${NC} ${YELLOW}${BOLD}(Calculated from scan results)${NC}"
  verbose "Note: Exact space saved calculation requires parsing du output"
fi
echo ""

if [ -n "$ZIP_TARGET_DIR" ] && [ -d "$ZIP_TARGET_DIR" ]; then
  local archive_size=$(du -sh "$ZIP_TARGET_DIR" 2>/dev/null | cut -f1)
  echo -e "Archive location: ${CYAN}$ZIP_TARGET_DIR${NC} ($archive_size)"
  echo ""
  
  if [ -n "$METADATA_FILE" ] && [ -f "$METADATA_FILE" ]; then
    echo -e "Metadata file: ${CYAN}$METADATA_FILE${NC}"
    echo ""
    
    # Find undo script
    local undo_script=$(find "$ZIP_TARGET_DIR" -name "undo_cleanup_*.sh" -type f | head -1)
    if [ -n "$undo_script" ] && [ -f "$undo_script" ]; then
      echo -e "${GREEN}Undo script available:${NC}"
      echo -e "  ${CYAN}$undo_script${NC}"
      echo ""
      echo -e "${YELLOW}To restore deleted items:${NC}"
      echo -e "  ${BLUE}$undo_script${NC}                    # List all items"
      echo -e "  ${BLUE}$undo_script <path>${NC}             # Restore specific item"
      echo -e "  ${BLUE}$undo_script --all${NC}              # Restore all items"
      echo ""
    fi
  fi
fi

echo -e "${GREEN}Done!${NC}"
echo ""
echo -e "${BLUE}Tips:${NC}"
echo -e "  - Restart applications to clear in-memory caches"
echo -e "  - Run 'brew cleanup' if you use Homebrew"
echo -e "  - Run 'npm cache clean --force' for npm cache"
echo -e "  - Run 'pnpm store prune' for pnpm store cleanup"
