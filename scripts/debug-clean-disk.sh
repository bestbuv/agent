#!/bin/bash

# Debug Mode for Disk Cleanup Script
# Provides detailed debugging, error tracing, and diagnostic information

set -e

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

SCRIPT_PATH="$(dirname "$0")/clean-disk.sh"

# Debug configuration
DEBUG_MODE=1
VERBOSE=1
ERROR_MODE=continue  # Don't exit on errors in debug mode

echo -e "${CYAN}${BOLD}╔════════════════════════════════════════╗${NC}"
echo -e "${CYAN}${BOLD}║  Disk Cleanup Script - Debug Mode       ║${NC}"
echo -e "${CYAN}${BOLD}╚════════════════════════════════════════╝${NC}"
echo ""

# Check script exists
if [ ! -f "$SCRIPT_PATH" ]; then
  echo -e "${RED}Error: Script not found: $SCRIPT_PATH${NC}"
  exit 1
fi

# System diagnostics
echo -e "${BLUE}${BOLD}System Diagnostics${NC}"
echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo -e "${CYAN}OS:${NC} $(uname -s)"
echo -e "${CYAN}Architecture:${NC} $(uname -m)"
echo -e "${CYAN}Shell:${NC} $SHELL"
echo -e "${CYAN}Bash Version:${NC} $BASH_VERSION"
echo ""

# Check dependencies
echo -e "${BLUE}${BOLD}Dependency Check${NC}"
echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""

check_command() {
  local cmd="$1"
  if command -v "$cmd" >/dev/null 2>&1; then
    local version=$($cmd --version 2>&1 | head -1 || echo "installed")
    echo -e "${GREEN}✓${NC} $cmd: $version"
    return 0
  else
    echo -e "${RED}✗${NC} $cmd: not found"
    return 1
  fi
}

check_command "bash" || echo -e "${YELLOW}Warning: Bash not found${NC}"
check_command "find" || echo -e "${YELLOW}Warning: find not found${NC}"
check_command "du" || echo -e "${YELLOW}Warning: du not found${NC}"
check_command "stat" || echo -e "${YELLOW}Warning: stat not found${NC}"
check_command "zip" || echo -e "${YELLOW}Warning: zip not found (archiving disabled)${NC}"
check_command "unzip" || echo -e "${YELLOW}Warning: unzip not found (undo disabled)${NC}"
check_command "awk" || echo -e "${YELLOW}Warning: awk not found (some features may be limited)${NC}"

echo ""

# Script validation
echo -e "${BLUE}${BOLD}Script Validation${NC}"
echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""

echo -e "${CYAN}Checking syntax...${NC}"
if bash -n "$SCRIPT_PATH" 2>&1; then
  echo -e "${GREEN}✓ Script syntax is valid${NC}"
else
  echo -e "${RED}✗ Script has syntax errors${NC}"
  exit 1
fi

echo ""
echo -e "${CYAN}Checking permissions...${NC}"
if [ -x "$SCRIPT_PATH" ]; then
  echo -e "${GREEN}✓ Script is executable${NC}"
else
  echo -e "${YELLOW}⚠ Script is not executable (chmod +x recommended)${NC}"
fi

echo ""

# Environment check
echo -e "${BLUE}${BOLD}Environment Check${NC}"
echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""

HOME_DIR="${HOME_DIR:-/Users/admini}"
echo -e "${CYAN}Home Directory:${NC} $HOME_DIR"

if [ -d "$HOME_DIR" ]; then
  echo -e "${GREEN}✓ Home directory exists${NC}"
  
  if [ -r "$HOME_DIR" ]; then
    echo -e "${GREEN}✓ Home directory is readable${NC}"
  else
    echo -e "${RED}✗ Home directory is not readable${NC}"
  fi
  
  if [ -w "$HOME_DIR" ]; then
    echo -e "${GREEN}✓ Home directory is writable${NC}"
  else
    echo -e "${YELLOW}⚠ Home directory is not writable${NC}"
  fi
  
  # Check disk space
  if command -v df >/dev/null 2>&1; then
    local available=$(df -h "$HOME_DIR" 2>/dev/null | tail -1 | awk '{print $4}')
    echo -e "${CYAN}Available Space:${NC} $available"
  fi
else
  echo -e "${RED}✗ Home directory does not exist${NC}"
fi

echo ""

# Test mode
echo -e "${BLUE}${BOLD}Test Execution${NC}"
echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo -e "${YELLOW}Running script in debug mode...${NC}"
echo -e "${YELLOW}Press Ctrl+C to cancel${NC}"
echo ""

# Run script with debug environment
export DEBUG_MODE=1
export VERBOSE=1
export ERROR_MODE=continue
export LOG_DIR="${LOG_DIR:-$HOME_DIR/.disk-cleanup-logs}"

# Create log directory
mkdir -p "$LOG_DIR"

echo -e "${CYAN}Debug environment:${NC}"
echo "  DEBUG_MODE=$DEBUG_MODE"
echo "  VERBOSE=$VERBOSE"
echo "  ERROR_MODE=$ERROR_MODE"
echo "  LOG_DIR=$LOG_DIR"
echo ""

read -p "$(echo -e ${YELLOW}Continue with script execution? [y/N]: ${NC})" -n 1 -r
echo ""

if [[ $REPLY =~ ^[Yy]$ ]]; then
  echo ""
  echo -e "${GREEN}Executing script...${NC}"
  echo ""
  
  # Execute with error trapping
  set +e
  bash -x "$SCRIPT_PATH" 2>&1 | tee "$LOG_DIR/debug_trace_$(date +%Y%m%d_%H%M%S).log"
  local exit_code=$?
  set -e
  
  echo ""
  echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
  if [ $exit_code -eq 0 ]; then
    echo -e "${GREEN}Script completed successfully${NC}"
  else
    echo -e "${RED}Script exited with code: $exit_code${NC}"
    echo -e "${YELLOW}Check logs in: $LOG_DIR${NC}"
  fi
else
  echo -e "${YELLOW}Debug session cancelled${NC}"
fi

echo ""
echo -e "${CYAN}Debug session complete${NC}"
