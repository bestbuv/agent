# Disk Cleanup Script - Testing & Debugging Guide

## Overview

This document describes the comprehensive testing and debugging suite for the disk cleanup script, including error handling, logging, and test procedures.

## Components

### 1. Main Script (`clean-disk.sh`)
- **Error Handling**: Comprehensive error handling with two modes:
  - `strict`: Exit on errors (default for production)
  - `continue`: Log errors and continue (for debugging)
- **Logging System**: Structured logging to files
- **Safety Checks**: Path validation and safety guards
- **Real-time Error Communication**: Errors displayed immediately

### 2. Test Suite (`test-clean-disk.sh`)
Comprehensive automated testing covering:
- Script existence and syntax validation
- Directory and file validation
- Error handling mechanisms
- Edge cases (empty dirs, long paths, special chars, symlinks)
- Performance benchmarks
- Safety checks
- Integration tests

### 3. Debug Mode (`debug-clean-disk.sh`)
Interactive debugging tool providing:
- System diagnostics
- Dependency checking
- Environment validation
- Trace execution with detailed logging

## Usage

### Running Tests

```bash
# Run full test suite
pnpm clean:disk:test
# or
./scripts/test-clean-disk.sh
```

### Debug Mode

```bash
# Run in debug mode
pnpm clean:disk:debug
# or
./scripts/debug-clean-disk.sh
```

### Production Mode with Logging

```bash
# Run with verbose logging
VERBOSE=1 ./scripts/clean-disk.sh

# Run with error continuation mode (for debugging)
ERROR_MODE=continue ./scripts/clean-disk.sh
```

## Logging System

### Log Files

All logs are stored in `~/.disk-cleanup-logs/`:

- **Main Log**: `cleanup_<SESSION_ID>.log`
  - All operations, info, warnings, and errors
  - Timestamped entries
  - Structured format

- **Error Log**: `errors_<SESSION_ID>.log`
  - Only error messages
  - Quick reference for issues

- **Debug Trace**: `debug_trace_<SESSION_ID>.log`
  - Full execution trace (when using debug mode)
  - Command-by-command execution

### Log Levels

1. **DEBUG**: Detailed diagnostic information
2. **INFO**: General operational messages
3. **WARNING**: Non-fatal issues that should be noted
4. **ERROR**: Fatal errors that prevent operation
5. **SUCCESS**: Successful operation confirmations

### Example Log Entry

```
[2024-01-15 14:30:25] [INFO] Starting cleanup process
[2024-01-15 14:30:26] [DEBUG] Removing file: /Users/admini/test.log
[2024-01-15 14:30:26] [SUCCESS] File removed successfully
[2024-01-15 14:30:27] [WARNING] Low disk space: 500MB available
[2024-01-15 14:30:28] [ERROR] Failed to remove: /Users/admini/protected_file (Permission denied)
```

## Error Handling

### Error Modes

#### Strict Mode (Default)
```bash
ERROR_MODE=strict ./scripts/clean-disk.sh
```
- Script exits immediately on any error
- Best for production use
- Ensures data integrity

#### Continue Mode (Debugging)
```bash
ERROR_MODE=continue ./scripts/clean-disk.sh
```
- Logs errors but continues execution
- Useful for identifying all issues in one run
- May leave partial cleanup state

### Error Types

1. **Validation Errors**: Invalid paths, missing directories
2. **Permission Errors**: Insufficient access rights
3. **Disk Space Errors**: Low available space
4. **Operation Errors**: Failed file operations
5. **Safety Errors**: Attempted unsafe operations

### Safety Checks

The script includes multiple safety mechanisms:

1. **Path Validation**: Ensures paths are within HOME_DIR
2. **Root Protection**: Prevents deletion of root directories
3. **Minimum Path Length**: Rejects paths shorter than 3 characters
4. **Directory Verification**: Checks existence and permissions before operations

## Test Coverage

### Unit Tests

- Script syntax validation
- Function parameter validation
- Error handling mechanisms
- Logging system functionality

### Integration Tests

- End-to-end script execution
- File system operations
- Archive creation and restoration
- Metadata generation

### Edge Case Tests

- Empty directories
- Very long paths (>200 chars)
- Paths with special characters
- Symlinks
- Permission-denied scenarios
- Disk space exhaustion

### Performance Tests

- File creation speed
- Scanning performance
- Archive creation time
- Large directory handling

## Debugging Workflow

### 1. Identify the Issue

Check error logs:
```bash
tail -f ~/.disk-cleanup-logs/errors_*.log
```

### 2. Run Debug Mode

```bash
./scripts/debug-clean-disk.sh
```

This will:
- Check system dependencies
- Validate environment
- Run script with trace output

### 3. Run Tests

```bash
./scripts/test-clean-disk.sh
```

Identify which tests fail to pinpoint the issue.

### 4. Analyze Logs

Review detailed logs:
```bash
cat ~/.disk-cleanup-logs/cleanup_*.log | grep ERROR
```

### 5. Fix and Re-test

After making changes:
1. Run syntax check: `bash -n scripts/clean-disk.sh`
2. Run test suite: `./scripts/test-clean-disk.sh`
3. Test specific scenario in debug mode

## Common Issues and Solutions

### Issue: "Permission denied"

**Cause**: Insufficient permissions for target directory

**Solution**:
- Check directory permissions: `ls -ld /path/to/dir`
- Run with appropriate user permissions
- Check if files are locked by other processes

### Issue: "Directory does not exist"

**Cause**: Path validation failed or directory was moved

**Solution**:
- Verify HOME_DIR is correct
- Check if directory exists: `test -d /path`
- Review validation logs

### Issue: "Low disk space"

**Cause**: Insufficient space for archives

**Solution**:
- Free up disk space
- Use smaller archive directory
- Skip archiving if not needed

### Issue: "Script syntax error"

**Cause**: Invalid bash syntax

**Solution**:
- Run syntax check: `bash -n scripts/clean-disk.sh`
- Review error message for line number
- Check for unclosed quotes, brackets, etc.

## Best Practices

1. **Always Test First**: Run test suite before production use
2. **Check Logs**: Review logs after each run
3. **Use Debug Mode**: When encountering issues, use debug mode
4. **Backup First**: Always backup important data
5. **Monitor Disk Space**: Ensure adequate space for archives
6. **Review Safety Checks**: Understand what the script will do

## Environment Variables

| Variable | Default | Description |
|----------|---------|-------------|
| `HOME_DIR` | `/Users/admini` | Target directory to clean |
| `VERBOSE` | `1` | Enable verbose output |
| `ERROR_MODE` | `strict` | Error handling mode |
| `LOG_DIR` | `$HOME_DIR/.disk-cleanup-logs` | Log directory |

## Continuous Integration

For CI/CD pipelines:

```bash
# Run tests
./scripts/test-clean-disk.sh

# Check exit code
if [ $? -eq 0 ]; then
  echo "All tests passed"
else
  echo "Tests failed - check logs"
  exit 1
fi
```

## Reporting Issues

When reporting issues, include:

1. **Error Message**: Exact error text
2. **Log Files**: Relevant log entries
3. **Environment**: OS, bash version, disk space
4. **Steps to Reproduce**: Exact commands used
5. **Expected Behavior**: What should have happened

## Maintenance

### Regular Tasks

1. **Review Logs**: Weekly review of error logs
2. **Update Tests**: Add tests for new edge cases
3. **Performance Monitoring**: Track execution times
4. **Safety Audit**: Review safety checks periodically

### Log Rotation

Logs can grow large over time. Consider:

```bash
# Rotate logs older than 30 days
find ~/.disk-cleanup-logs -name "*.log" -mtime +30 -delete
```

## Support

For issues or questions:
1. Check this documentation
2. Review error logs
3. Run debug mode
4. Check test suite results
