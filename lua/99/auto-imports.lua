local M = {}

--- @class _99.AutoImportRegion
--- @field file_path string
--- @field marker_line number 1-based line of marker
--- @field start_line number 1-based first line of region (= marker_line)
--- @field end_line number 1-based last line of region (line before blank)
--- @field content string[] lines from start_line to end_line inclusive

--- Region = marker line through line before next blank line.
--- Returns nil if marker not found or inputs invalid.
--- @param file_path string
--- @param lines string[]
--- @param marker string
--- @return _99.AutoImportRegion|nil
function M.detect_in_lines(file_path, lines, marker)
  if not marker or marker == "" then
    return nil
  end
  if not lines or #lines == 0 then
    return nil
  end

  local marker_lower = marker:lower()
  local marker_line = nil
  for i, line in ipairs(lines) do
    if line:lower():find(marker_lower, 1, true) then
      marker_line = i
      break
    end
  end

  if not marker_line then
    return nil
  end

  local end_line = #lines
  for i = marker_line + 1, #lines do
    if lines[i]:match("^%s*$") then
      end_line = i - 1
      break
    end
  end

  local content = {}
  for i = marker_line, end_line do
    table.insert(content, lines[i])
  end

  return {
    file_path = file_path,
    marker_line = marker_line,
    start_line = marker_line,
    end_line = end_line,
    content = content,
  }
end

--- Scans file for the marker substring (case-insensitive).
--- Region = marker line through line before next blank line.
--- Returns nil if file unreadable or marker not found.
--- @param file_path string
--- @param marker string
--- @return _99.AutoImportRegion|nil
function M.detect(file_path, marker)
  if not file_path or file_path == "" then
    return nil
  end

  local file = io.open(file_path, "r")
  if not file then
    return nil
  end

  local lines = {}
  for line in file:lines() do
    table.insert(lines, line)
  end
  file:close()

  return M.detect_in_lines(file_path, lines, marker)
end

return M
