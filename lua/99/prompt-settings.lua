---@param buffer number
---@return string
local function get_file_contents(buffer)
  local lines = vim.api.nvim_buf_get_lines(buffer, 0, -1, false)
  return table.concat(lines, "\n")
end

--- @class _99.Prompts.SpecificOperations
--- @field visual_selection fun(range: _99.Range): string
--- @field semantic_search fun(): string
--- @field vibe fun(): string
--- @field tutorial fun(): string
--- @field extract_class fun(filepath: string, line_text: string, line_num: number, file_contents: string): string
--- @field prompt fun(prompt: string, action: string, name?: string): string
--- @field role fun(): string
--- @field read_tmp fun(): string
local prompts = {
  role = function()
    return [[ You are a software engineering assistant mean to create robust and conanical code ]]
  end,
  tutorial = function()
    return [[
You are given a prompt and context and you must craft a tutorial.  If a set of
context has links, read through them thoroughly and decide which ones to retrieve.
Once you have fetched all the relavent content, review it thoroughly before
crafting the tutorial

<Rule>The response format must be valid Markdown</Rule>
<Rule>The first line of the response must be the title of the tutorial</Rule>
]]
  end,
  semantic_search = function()
    return [[
<Output>
/path/to/project/src/foo.js:24:8,3,Some notes here about some stuff, it can contain commas
/path/to/project/src/foo.js:71:12,7,more notes, everything is great!
/path/to/project/src/bar.js:13:2,1,more notes again, this time specfically about bar and why bar is so important
/path/to/project/src/baz.js:1:1,52,Notes about why baz is very important to the results
</Output>
<Rule>Text locations are in the format of: /path/to/file.ext:lnum:cnum,X,NOTES
lnum = starting line number 1 based
cnum = starting column number 1 based
X = how many lines should be highlighted
NOTES = A text description of why this highlight is important

See <Output> for example
</Rule>
<Rule>NOTES cannot have new lines</Rule>
<Rule>You must adhere to the output format</Rule>
<Rule>Double check output format before writing it to the file</Rule>
<Rule>Each location is separated by new lines</Rule>
<Rule>Each path is specified in absolute pathing</Rule>
<Rule>You can provide notes you think are relevant per location</Rule>
<Rule>You must provide output without any commentary, just text locations</Rule>
<Example>
You have found 3 locations in files foo.js, bar.js, and baz.js.
There are 2 locations in foo.js, 1 in bar.js and baz.js.
<Meaning>
This means that the search results found
foo.js at line 24, char 8 and the next 2 lines
foo.js at line 71, char 12 and the next 6 lines
bar.js at line 13, char 2
baz.js at line 1, char 1 and the next 51 lines
</Meaning>
</Example>
<TaskDescription>
you are given a prompt and you must search through this project and return code that matches the description provided.
</TaskDescription>
]]
  end,
  vibe = function()
    return [[
<Output>
/path/to/project/src/foo.js:24:8,3,Some notes here about some stuff, it can contain commas
/path/to/project/src/foo.js:71:12,7,more notes, everything is great!
/path/to/project/src/bar.js:13:2,1,more notes again, this time specfically about bar and why bar is so important
/path/to/project/src/baz.js:1:1,52,Notes about why baz is very important to the results
</Output>
<Rule>Text locations are in the format of: /path/to/file.ext:lnum:cnum,X,NOTES
lnum = starting line number 1 based
cnum = starting column number 1 based
X = how many lines should be highlighted
NOTES = A text description of why this highlight is important

See <Output> for example
</Rule>
<Rule>NOTES cannot have new lines</Rule>
<Rule>You must adhere to the output format</Rule>
<Rule>Double check output format before writing it to the file</Rule>
<Rule>Each location is separated by new lines</Rule>
<Rule>Each path is specified in absolute pathing</Rule>
<Rule>You can provide notes you think are relevant per location</Rule>
<Example>
You have found 3 locations in files foo.js, bar.js, and baz.js.
There are 2 locations in foo.js, 1 in bar.js and baz.js.
<Meaning>
This means that the search results found
foo.js at line 24, char 8 and the next 2 lines
foo.js at line 71, char 12 and the next 6 lines
bar.js at line 13, char 2
baz.js at line 1, char 1 and the next 51 lines
</Meaning>
</Example>
<TaskDescription>
You are given a <Prompt> and you must implement it.  Every change you make must
be describe according to <Output> placed in <TEMP_FILE>.
Never respond as output what you have done.
Always use the temporary file as the place to describe your actions according to Output rules
</TaskDescription>
]]
  end,
  --- @param filepath string  absolute path to current file
  --- @param line_text string the cursor line content
  --- @param line_num number   1-based line number of the cursor line
  --- @param file_contents string  full file contents
  --- @return string
  extract_class = function(filepath, line_text, line_num, file_contents)
    return string.format(
      [[
<TaskDescription>
You are given a single line of source code (TARGET_LINE) within a file (FILE).
Your job is to scaffold a class implementation based on calls made to that class
in this file.

Steps you must perform:
1. Parse TARGET_LINE and identify the call expression of interest.
   - It may be an instance call:    foo.doStuff() / foo:doStuff() / foo->doStuff()
   - Or a static / class-level call: Foo.create() / Foo::create() / Foo.new()
2. Determine the CLASS NAME the call belongs to.
   - For instance calls, trace the receiver (e.g. `foo`) back through FILE to its
     declaration (e.g. `local foo = Bar.new()` => class is `Bar`,
     `let foo: Baz = ...` => class is `Baz`,
     `foo := NewQux()` => class is `Qux`, etc.).
   - For static/class-level calls, the receiver IS the class name.
   - If you genuinely cannot determine the class, abort: write a single line to
     TEMP_FILE: `ERROR: <reason>` and stop.
3. Scan the ENTIRE FILE and collect every distinct call site that targets the
   SAME receiver / class. Both instance method calls AND static calls count if
   they belong to that class. Use call sites to infer:
   - method/function name
   - argument count and best-guess argument names + types (from the call args)
   - whether each call is static or instance
   - return type hints (from how the result is used, if anything)
4. Locate the class file in the project (search the project; respect the
   project's existing structure, naming conventions, directory layout, module
   system, and language idioms).
   - If the class file does NOT exist: CREATE it in the conventional location
     for this project. Implement EVERY collected method with a reasonable body
     based on the inferred signature and surrounding context. Do not leave
     stubs.
   - If the class file EXISTS: read it. Determine which of the collected
     methods are missing. ADD ONLY the missing methods. Do not modify or
     reorder existing methods.
5. Above EVERY method/function you add, place a single comment line that says
   exactly: `Generated by Claude` (use the correct comment syntax for the
   target language: `--`, `//`, `#`, etc.).
6. Implement methods with real bodies, matching the conventions and style of
   the surrounding project code.

Output rules:
- You MAY (and should) directly modify or create the class file in the project.
- You MUST NOT modify FILE itself.
- You MUST write a report to TEMP_FILE describing the work done. The report
  format is line-based:
    Line 1, ONLY if a brand new class file was created:
        CREATED_FILE:/absolute/path/to/new_file.ext
    Then one line per added/created method, in this format:
        /absolute/path/to/class_file.ext:LNUM:CNUM,1,Generated <method_name>
  Where LNUM/CNUM point at the first line/column of the new method. The `1`
  is the highlight length and is required. The note must not contain newlines.
- Do NOT write conversational output. Write the file changes + the TEMP_FILE
  report only.
- If no methods needed to be added (e.g. class already had all of them), still
  write a single informational line to TEMP_FILE:
      /absolute/path/to/class_file.ext:1:1,1,No missing methods
</TaskDescription>
<FILE_PATH>%s</FILE_PATH>
<TARGET_LINE_NUMBER>%d</TARGET_LINE_NUMBER>
<TARGET_LINE>%s</TARGET_LINE>
<FILE_CONTENTS>
%s
</FILE_CONTENTS>
]],
      filepath,
      line_num,
      line_text,
      file_contents
    )
  end,
  output_file = function()
    return [[
NEVER alter any file other than TEMP_FILE.
never provide the requested changes as conversational output. Return only the code.
ONLY provide requested changes by writing the change to TEMP_FILE
]]
  end,
  --- @param prompt string
  --- @param action string
  --- @param name? string defaults to DIRECTIONS
  --- @return string
  prompt = function(prompt, action, name)
    name = name or "Prompt"
    return string.format(
      [[
<Context>
%s
</Context>
<%s>
%s
</%s>
]],
      action,
      name,
      prompt,
      name
    )
  end,
  visual_selection = function(range)
    return string.format(
      [[
You receive a selection in neovim that you need to replace with new code.
The selection's contents may contain notes, incorporate the notes every time if there are some.
consider the context of the selection and what you are suppose to be implementing
<SELECTION_LOCATION>
%s
</SELECTION_LOCATION>
<SELECTION_CONTENT>
%s
</SELECTION_CONTENT>
<FILE_CONTAINING_SELECTION>
%s
</FILE_CONTAINING_SELECTION>
]],
      range:to_string(),
      range:to_text(),
      get_file_contents(range.buffer)
    )
  end,
  read_tmp = function()
    return [[
never attempt to read TEMP_FILE.
It is purely for output.
Previous contents, which may not exist, can be written over without worry
After writing TEMP_FILE once you should be done.  Be done and end the session.
]]
  end,
  --- @param region _99.AutoImportRegion
  --- @return string
  auto_import = function(region)
    return string.format(
      [[
<AutoImportRegion>
<File>%s</File>
<Lines>%d-%d</Lines>
<Content>
%s
</Content>
</AutoImportRegion>
<Rule>If your implementation creates new source files, add an import/require statement for each new file to the AutoImportRegion above. Use the conventions of the file's language (e.g. require in Lua, import in JS/TS/Python, use in Rust, import in Go).</Rule>
<Rule>Only modify lines %d-%d of the file identified as AutoImportRegion. Do not remove the marker line. Do not touch any other line of that file.</Rule>
<Rule>If no new files are created, do not modify the AutoImportRegion.</Rule>
<Rule>If an import already exists in the region, do not duplicate it.</Rule>
]],
      region.file_path,
      region.start_line,
      region.end_line,
      table.concat(region.content, "\n"),
      region.start_line,
      region.end_line
    )
  end,
}

--- @class _99.Prompts
local prompt_settings = {
  prompts = prompts,

  --- @param tmp_file string
  --- @return string
  tmp_file_location = function(tmp_file)
    return string.format("<TEMP_FILE>%s</TEMP_FILE>", tmp_file)
  end,

  --- @return string
  only_tmp_file_change = function()
    return string.format(
      "<MustObey>\n%s\n%s\n</MustObey>",
      prompts.output_file(),
      prompts.read_tmp()
    )
  end,

  ---@param full_path string
  ---@param range _99.Range
  ---@return string
  get_file_location = function(full_path, range)
    return string.format(
      "<Location><File>%s</File><Function>%s</Function></Location>",
      full_path,
      range:to_string()
    )
  end,

  --- @param range _99.Range
  get_range_text = function(range)
    return string.format("<FunctionText>%s</FunctionText>", range:to_text())
  end,
}

return prompt_settings
