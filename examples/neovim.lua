-- Run :luafile examples/neovim.lua in an example source buffer after
-- building the Wasm CLI. All paths are relative to this file, not Neovim's cwd.
local here = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h"):gsub("\\", "/")
local wasm = here .. "/../_build/wasm/debug/build/cmd/main/main.wasm"
local tags = here .. "/demo.tags"
local buf = vim.api.nvim_get_current_buf()
if vim.b[buf].moonreadtags_attached then return end

local job, reply, problem
local sequence = 0

local function stop()
  if not job then return end
  local previous = job
  job = nil
  vim.b[buf].moonreadtags_job = nil
  vim.fn.jobstop(previous)
end

local function start()
  local partial = ""
  local id = vim.fn.jobstart({ "moonrun", wasm, "--", "serve", tags }, {
    on_stdout = function(channel, chunks)
      if channel ~= job then return end
      -- Neovim can split one JSON line across multiple callbacks.
      for i, chunk in ipairs(chunks) do
        if i == 1 then
          partial = partial .. chunk
        else
          local ok, data = pcall(vim.json.decode, partial)
          if not ok or type(data) ~= "table" then
            problem = "Invalid response from serve"
          elseif data.id == sequence then
            reply = data
          end
          partial = chunk
        end
      end
    end,
    on_stderr = function(channel, chunks)
      if channel ~= job then return end
      local message = vim.trim(table.concat(chunks, "\n"))
      if message ~= "" then problem = message end
    end,
    on_exit = function(channel)
      if channel ~= job then return end
      job = nil
      if vim.api.nvim_buf_is_valid(buf) then vim.b[buf].moonreadtags_job = nil end
      problem = problem or "serve exited"
    end,
  })
  if id <= 0 then
    problem = "Cannot start moonrun"
    return
  end
  job = id
  vim.b[buf].moonreadtags_job = job
end

local function request(options)
  sequence = sequence + 1
  options.id = sequence
  reply, problem = nil, nil
  if not job then start() end
  if job then
    vim.fn.chansend(job, vim.json.encode(options) .. "\n")
    -- Keep this example synchronous, with a timeout and a single worker.
    vim.wait(5000, function() return reply ~= nil or problem ~= nil end, 5)
  end
  if not reply then
    stop()
    vim.notify("MoonReadtags: " .. (problem or "serve timed out"), vim.log.levels.ERROR)
    return nil
  end
  if reply.error then
    vim.notify("MoonReadtags: " .. reply.error, vim.log.levels.ERROR)
    return nil
  end
  return reply
end

local function definition(cmd)
  local name = cmd.args ~= "" and cmd.args or vim.fn.expand("<cword>")
  local path = vim.api.nvim_buf_get_name(0):gsub("\\", "/")
  if not vim.startswith(path, here .. "/") then
    vim.notify("Open a source file under examples/ first", vim.log.levels.WARN)
    return
  end
  local result = request({ name = name, kind = "f", file = path:sub(#here + 2), limit = 2 })
  if not result then return end
  local hits = result.items
  if #hits ~= 1 or not hits[1].line or hits[1].line > vim.api.nvim_buf_line_count(0) then
    vim.notify("No unique source line for " .. name, vim.log.levels.WARN)
    return
  end
  vim.api.nvim_win_set_cursor(0, { hits[1].line, 0 })
end

local function candidates(prefix)
  local items = {}
  local result = request({ name = prefix, kind = "f", prefix = true, ignore_case = true })
  if not result then return items end
  for _, hit in ipairs(result.items) do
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

vim.api.nvim_buf_create_user_command(buf, "ReadtagsDefinition", definition, { nargs = "?" })
vim.api.nvim_buf_create_user_command(buf, "ReadtagsReload", function()
  local result = request({ op = "reload" })
  if result then vim.notify("MoonReadtags: " .. result.definitions .. " definitions") end
end, {})
vim.api.nvim_buf_create_user_command(buf, "ReadtagsStop", stop, {})
vim.api.nvim_create_autocmd({ "BufHidden", "BufUnload" }, { buffer = buf, callback = stop })
vim.keymap.set("i", "<C-x><C-u>", complete, { buffer = buf, desc = "MoonReadtags functions" })
vim.b[buf].moonreadtags_attached = true
