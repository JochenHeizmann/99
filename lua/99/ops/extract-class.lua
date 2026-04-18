local CleanUp = require("99.ops.clean-up")
local QFixHelpers = require("99.ops.qfix-helpers")
local AutoImports = require("99.auto-imports")
local Mark = require("99.ops.marks")
local RequestStatus = require("99.ops.request_status")
local geo = require("99.geo")

local Range = geo.Range
local Point = geo.Point

local make_observer = CleanUp.make_observer
local make_clean_up = CleanUp.make_clean_up

--- @param response string
--- @return string?, string  created_file, remaining_response
local function extract_created_file(response)
  local first_nl = response:find("\n", 1, true)
  local first_line
  local rest
  if first_nl then
    first_line = response:sub(1, first_nl - 1)
    rest = response:sub(first_nl + 1)
  else
    first_line = response
    rest = ""
  end

  local path = first_line:match("^CREATED_FILE:(.+)$")
  if path then
    return vim.trim(path), rest
  end
  return nil, response
end

--- @param context _99.Prompt
--- @param response string
local function finish_extract_class(context, response)
  local logger = context.logger:set_area("extract_class")

  local created_file, remaining = extract_created_file(response)
  local qf_list = QFixHelpers.create_qfix_entries(remaining)
  logger:debug("qf_list created", "qf_list", qf_list)

  local data = context:extract_class_data()
  data.response = response
  data.qfix_items = qf_list
  data.created_file = created_file

  if created_file and created_file ~= "" then
    vim.cmd("edit " .. vim.fn.fnameescape(created_file))
  end

  if #qf_list > 0 then
    require("99").open_qfix_for_request(context)
  else
    vim.notify("extract_class: no methods reported", vim.log.levels.INFO)
  end
end

--- @param buffer number
--- @param region _99.AutoImportRegion
--- @param file_lines string[]
local function setup_import_marks(context, buffer, region, file_lines)
  local end_line_text = file_lines[region.end_line] or ""
  local end_col = math.max(1, #end_line_text)
  local range = Range:new(
    buffer,
    Point:from_1_based(region.start_line, 1),
    Point:from_1_based(region.end_line, end_col)
  )

  local top_mark = Mark.mark_above_range(range)
  local bottom_mark = Mark.mark_point(buffer, range.end_)
  context.marks.auto_import_top = top_mark
  context.marks.auto_import_bottom = bottom_mark

  local top_status = RequestStatus.new(
    250,
    context._99.ai_stdout_rows or 1,
    "Auto-importing",
    top_mark
  )
  local bottom_status = RequestStatus.new(250, 1, "Auto-importing", bottom_mark)
  context:add_clean_up(make_clean_up(function()
    top_status:stop()
    bottom_status:stop()
  end))
  top_status:start()
  bottom_status:start()
end

--- @param context _99.Prompt
local function extract_class(context)
  local logger = context.logger:set_area("extract_class")

  local buffer = vim.api.nvim_get_current_buf()
  local cursor = vim.api.nvim_win_get_cursor(0)
  local line_num = cursor[1]
  local line_text =
    vim.api.nvim_buf_get_lines(buffer, line_num - 1, line_num, false)[1] or ""
  local file_lines = vim.api.nvim_buf_get_lines(buffer, 0, -1, false)
  local file_contents = table.concat(file_lines, "\n")
  local filepath = context.full_path

  logger:debug(
    "extract_class start",
    "filepath",
    filepath,
    "line_num",
    line_num,
    "line_text",
    line_text
  )

  local prompt = context._99.prompts.prompts.extract_class(
    filepath,
    line_text,
    line_num,
    file_contents,
    context.model
  )

  context:add_prompt_content(prompt)

  local region = AutoImports.detect_in_lines(
    filepath,
    file_lines,
    context._99.auto_import_marker
  )
  if region then
    logger:debug(
      "auto-import region detected",
      "lines",
      region.start_line .. "-" .. region.end_line
    )
    context:add_prompt_content(
      context._99.prompts.prompts.auto_import(region)
    )
    context:add_prompt_content(string.format(
      [[<Rule>Exception to the extract_class TaskDescription "You MUST NOT modify FILE itself" instruction: you MAY modify lines %d-%d of FILE (the AutoImportRegion) to add an import/require statement for the newly created class file. This exception applies ONLY to those lines, and ONLY when a brand new class file is created (i.e. when you emit CREATED_FILE). If the class file already existed, do not modify FILE at all.</Rule>]],
      region.start_line,
      region.end_line
    ))
    setup_import_marks(context, buffer, region, file_lines)
  end

  context:start_request(make_observer(context, function(status, response)
    if status == "cancelled" then
      logger:debug("request cancelled for extract_class")
    elseif status == "failed" then
      logger:error(
        "request failed for extract_class",
        "error response",
        response or "no response provided"
      )
    elseif status == "success" then
      finish_extract_class(context, response)
      context._99:sync()
    end
  end))
end

return extract_class
