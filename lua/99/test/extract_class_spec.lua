-- luacheck: globals describe it assert
local _99 = require("99")
local test_utils = require("99.test.test_utils")
local Prompt = require("99.prompt")
local extract_class = require("99.ops.extract-class")
local eq = assert.are.same

--- @param content string[]
--- @param row number
--- @param col number
--- @return _99.test.Provider, number
local function setup(content, row, col)
  local provider = test_utils.TestProvider.new()
  _99.setup(test_utils.get_test_setup_options({}, provider))
  local buffer = test_utils.create_file(content, "lua", row, col)
  return provider, buffer
end

local content = {
  "local Bar = require('bar')",
  "local foo = Bar.new()",
  "local s = foo:do_thing(1, 'hello')",
  "foo:another(s)",
  "Bar.static_call('x')",
}

describe("extract_class", function()
  it("creates context and dispatches a request to the provider", function()
    local p = setup(content, 3, 1)
    local state = _99.__get_state()
    local context = Prompt.extract_class(state)

    eq(0, state.tracking:active_count())

    extract_class(context)

    eq(1, state.tracking:active_count())
    assert.is_not_nil(p.request)
    assert.is_not_nil(p.request.query)
    -- prompt should embed the target line and file path
    assert.is_truthy(p.request.query:find("foo:do_thing", 1, true))
    assert.is_truthy(p.request.query:find("TARGET_LINE_NUMBER", 1, true))
  end)

  it("parses CREATED_FILE prefix and qfix entries on success", function()
    local p = setup(content, 3, 1)
    local state = _99.__get_state()
    local context = Prompt.extract_class(state)

    extract_class(context)

    local new_file = vim.fn.tempname() .. "_bar.lua"
    local response = table.concat({
      "CREATED_FILE:" .. new_file,
      new_file .. ":1:1,1,Generated new",
      new_file .. ":5:1,1,Generated do_thing",
      new_file .. ":10:1,1,Generated another",
      new_file .. ":15:1,1,Generated static_call",
    }, "\n")

    p:resolve("success", response)
    test_utils.next_frame()

    local data = context:extract_class_data()
    eq(new_file, data.created_file)
    eq(4, #data.qfix_items)
    eq("Generated new", data.qfix_items[1].text)
    eq(new_file, data.qfix_items[1].filename)
  end)

  it("handles response with no CREATED_FILE prefix (existing class)", function()
    local p = setup(content, 3, 1)
    local state = _99.__get_state()
    local context = Prompt.extract_class(state)

    extract_class(context)

    local existing_file = vim.fn.tempname() .. "_bar.lua"
    local response = table.concat({
      existing_file .. ":42:1,1,Generated do_thing",
      existing_file .. ":55:1,1,Generated another",
    }, "\n")

    p:resolve("success", response)
    test_utils.next_frame()

    local data = context:extract_class_data()
    eq(nil, data.created_file)
    eq(2, #data.qfix_items)
  end)

  it("does not crash on failure", function()
    local p = setup(content, 3, 1)
    local state = _99.__get_state()
    local context = Prompt.extract_class(state)

    extract_class(context)

    p:resolve("failed", "boom")
    test_utils.next_frame()

    local data = context:extract_class_data()
    eq(0, #data.qfix_items)
    eq(nil, data.created_file)
  end)

  it(
    "includes AutoImportRegion in prompt when marker is present in file",
    function()
      local content_with_marker = {
        "local Bar = require('bar')",
        "local foo = Bar.new()",
        "local s = foo:do_thing(1, 'hello')",
        "foo:another(s)",
        "-- Imports by claude",
        "local Existing = require('existing')",
        "",
        "local other = 'stuff'",
      }
      local p = setup(content_with_marker, 3, 1)
      local state = _99.__get_state()
      local context = Prompt.extract_class(state)

      extract_class(context)

      assert.is_not_nil(p.request)
      assert.is_truthy(p.request.query:find("AutoImportRegion", 1, true))
      assert.is_truthy(
        p.request.query:find("Imports by claude", 1, true)
      )
      assert.is_truthy(
        p.request.query:find("Exception to the extract_class", 1, true)
      )
    end
  )

  it("omits AutoImportRegion from prompt when marker is absent", function()
    local p = setup(content, 3, 1)
    local state = _99.__get_state()
    local context = Prompt.extract_class(state)

    extract_class(context)

    assert.is_not_nil(p.request)
    assert.is_nil(p.request.query:find("AutoImportRegion", 1, true))
    assert.is_nil(
      p.request.query:find("Exception to the extract_class", 1, true)
    )
  end)

  it("does not crash on cancellation", function()
    local p = setup(content, 3, 1)
    local state = _99.__get_state()
    local context = Prompt.extract_class(state)

    extract_class(context)
    assert.is_not_nil(p.request)

    _99.stop_all_requests()
    test_utils.next_frame()

    p:resolve("success", "should not be applied")
    test_utils.next_frame()

    local data = context:extract_class_data()
    eq(0, #data.qfix_items)
    eq(nil, data.created_file)
  end)
end)
