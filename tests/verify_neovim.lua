-- Run from the repository root with nvim --headless -u NONE -i NONE -n -l tests/verify_neovim.lua
vim.cmd("edit examples/src/query.c")
vim.cmd("luafile examples/neovim.lua")
vim.cmd("ReadtagsDefinition parse")
assert(vim.fn.line(".") == 9 and vim.fn.getline("."):match("parse%("))
local worker = vim.b.moonreadtags_job
assert(worker and worker > 0)
vim.cmd("ReadtagsReload")
assert(vim.b.moonreadtags_job == worker)

-- Exercise the real insert mapping and inspect the entries Neovim displays.
vim.opt.completeopt = { "menuone", "noselect", "noinsert" }
local items = {}
vim.api.nvim_create_autocmd("CompleteChanged", {
  callback = function()
    local shown = vim.fn.complete_info({ "items" }).items
    if #shown > 0 then items = shown end
  end,
})
local keys = vim.api.nvim_replace_termcodes("oPaR<C-x><C-u><C-n><C-n><C-n><C-y><Esc>", true, false, true)
vim.api.nvim_feedkeys(keys, "xt", false)
assert(#items == 3, vim.inspect(items))
assert(items[1].word == "parse" and items[1].menu == "src/config.c:5")
assert(items[2].word == "parse" and items[2].menu == "src/query.c:9")
assert(items[3].word == "parse_url" and items[3].menu == "src/url.c:5")
assert(vim.fn.getline(".") == "parse_url")
assert(vim.b.moonreadtags_job == worker)

vim.cmd("edit! examples/src/config.c")
assert(vim.fn.jobwait({ worker }, 2000)[1] ~= -1)
assert(vim.fn.exists(":ReadtagsDefinition") == 0)
vim.cmd("luafile examples/neovim.lua")
vim.cmd("ReadtagsDefinition parse")
assert(vim.fn.line(".") == 5 and vim.fn.getline("."):match("parse%("))
local second = vim.b.moonreadtags_job
vim.cmd("ReadtagsStop")
assert(vim.b.moonreadtags_job == nil)
assert(vim.fn.jobwait({ second }, 2000)[1] ~= -1)
vim.cmd("ReadtagsDefinition parse")
assert(vim.b.moonreadtags_job and vim.b.moonreadtags_job ~= second)
vim.cmd("ReadtagsStop")
print("PASS: Neovim reuses a worker for jumps, reload and completion, and stops it on unload.")
