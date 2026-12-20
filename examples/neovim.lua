-- Run :luafile examples/neovim.lua in an example source buffer after
-- building the Wasm CLI. All paths are relative to this file, not Neovim's cwd.
local here = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h"):gsub("\\", "/")
local wasm = here .. "/../_build/wasm/debug/build/cmd/main/main.wasm"
local tags = here .. "/demo.tags"

local function find(name, options)
  local args = { "moonrun", wasm, "--", "find", tags, name, "--locations", "--kind", "f" }
  vim.list_extend(args, options)
  -- Pass an argument list directly. Symbols and paths never become shell commands.
  local output = vim.fn.system(args)
  if vim.v.shell_error ~= 0 then
    vim.notify("MoonReadtags: " .. output, vim.log.levels.ERROR)
    return {}
  end
  return vim.json.decode(output)
end

local function definition(cmd)
  local name = cmd.args ~= "" and cmd.args or vim.fn.expand("<cword>")
  local path = vim.api.nvim_buf_get_name(0):gsub("\\", "/")
  if not vim.startswith(path, here .. "/") then
    vim.notify("Open a source file under examples/ first", vim.log.levels.WARN)
    return
  end
  local hits = find(name, { "--file", path:sub(#here + 2) })
  if #hits ~= 1 or not hits[1].line or hits[1].line > vim.api.nvim_buf_line_count(0) then
    vim.notify("No unique source line for " .. name, vim.log.levels.WARN)
    return
  end
  vim.api.nvim_win_set_cursor(0, { hits[1].line, 0 })
end

local function candidates(prefix)
  local items = {}
  for _, hit in ipairs(find(prefix, { "--prefix", "--ignore-case", "--limit", "50" })) do
    local label = hit.file .. (hit.line and ":" .. hit.line or "")
    -- Keep the same word from separate files as distinct choices.
    table.insert(items, { word = hit.name, menu = label, kind = hit.kind, dup = 1, icase = 1 })
  end
  return items
end

local function complete()
  local before = vim.fn.getline("."):sub(1, vim.fn.col(".") - 1)
  local prefix = before:match("[%w_]+$")
  if prefix then
    vim.fn.complete(#before - #prefix + 1, candidates(prefix))
  end
end

vim.api.nvim_buf_create_user_command(0, "ReadtagsDefinition", definition, { nargs = "?" })
vim.keymap.set("i", "<C-x><C-u>", complete, { buffer = true, desc = "MoonReadtags functions" })
