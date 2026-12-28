# MoonReadtags · Universal Ctags 符号查询

MoonReadtags 用 MoonBit 读取 Universal Ctags 的传统 tags 文件和 JSON Lines 索引。可以从多个同名定义中找到当前文件的函数，让编辑器复用同一份索引做补全，或把代码库导出为可离线搜索和阅读的 HTML 页面。

| 任务 | 推荐入口 |
| --- | --- |
| 在 MoonBit 里查询 | [库调用示例](https://github.com/LING71671/MoonReadtags/blob/v0.2.1/API.mbt.md) |
| 从终端查找定义 | [命令行示例](#在仓库中运行命令行工具) |
| 在编辑器里反复查询 | [标准输入输出协议](https://github.com/LING71671/MoonReadtags/blob/v0.2.1/PROTOCOL.md) |
| 制作单文件源码页 | [zlib 示例](#在单个-html-文件中离线阅读源码) |

## 在 MoonBit 项目中使用

安装 [MoonBit 工具链](https://www.moonbitlang.com/download)，用 `moon version --all` 确认 `moonc` 至少为 `1.0.0-rc3`。在调用方的模块根目录安装 [LING71671/readtags](https://mooncakes.io/docs/LING71671/readtags@0.2.1)。[v0.2.1 源码](https://github.com/LING71671/MoonReadtags/tree/v0.2.1) 和[版本说明](https://github.com/LING71671/MoonReadtags/blob/v0.2.1/CHANGELOG.md) 可在 GitHub 查阅。

```sh
moon add LING71671/readtags@0.2.1
```

在普通 `.mbt` 文件中使用时，将 `"LING71671/readtags"` 加入调用方 `moon.pkg` 的 `import` 列表。如果仅在黑盒测试里试用，使用下面的测试专用导入即可避免未使用依赖的警告。

```moonbit
import {
  "LING71671/readtags",
} for "test"
```

将以下代码保存为 `lookup_test.mbt`，运行 `moon test --deny-warn`。

```mbt check
///|
test "find the definition in query.c" {
  let tags = @readtags.parse("parse\tsrc/config.c\t5\tf\nparse\tsrc/query.c\t9\tf")
  let matches = @readtags.query(tags, "parse", file="src/query.c")
  assert_eq(matches.length(), 1)
  assert_eq(matches[0].location().line, Some(9))
}
```

一次查询可以直接用 `query`。连续查询时，可以用 `Index` 按名称建立索引，按过滤后的匹配项分页，保留同名定义在输入中的顺序。

```mbt check
///|
test "complete function names in pages" {
  let index = @readtags.Index(@readtags.parse(
    "parse\ta.c\t5\tf\nParser\ta.h\t3\ts\nparse_url\tb.c\t7\tf",
  ))
  let filter = @readtags.Filter("PAR", prefix=true, ignore_case=true, kind="f")
  let page = index.search(filter, limit=1)
  assert_eq(page.items[0].name, "parse")
  assert_true(page.has_more)
  assert_eq(index.search(filter, offset=1).items[0].name, "parse_url")
}
```

## 在仓库中运行命令行工具

CI 固定使用 `moonc 1.0.0-rc3+59b6157b9` 及同版 core。库支持 Wasm、Wasm GC、JavaScript 和 Native，命令行使用 core 的异步文件接口，支持 Wasm（默认）和 Native。

首次试用可直接获取与上面安装命令对应的版本。仓库已附带示例索引，无需安装 Ctags。构建后会生成 `_build` 目录。

```sh
git clone --depth 1 --branch v0.2.1 https://github.com/LING71671/MoonReadtags.git
cd MoonReadtags
moon build --target wasm --deny-warn
moon run cmd/main -- --version
```

版本应为 `MoonReadtags 0.2.1`。在仓库根目录运行以下命令。输出重定向请使用新路径，Windows 上建议使用 PowerShell 7.4 或更高版本。

```sh
moon run cmd/main -- find examples/demo.tags parse --file src/query.c
moon run cmd/main -- find examples/demo.tags par --prefix --ignore-case --kind f
moon run cmd/main -- stats examples/demo.tags
moon run cmd/main -- find examples/sorted.tags par --prefix --sorted --offset 1 --limit 2
moon run cmd/main -- list examples/demo.tags --kind f --jsonl
moon run cmd/main -- list examples/demo.tags --html . > examples/symbols.html
```

第一条命令只返回 [src/query.c 第 9 行](examples/src/query.c#L9) 的 `parse`。第二条返回三个函数，排除了结构体 `Parser`。统计结果为 4 条定义、4 个文件和 3 个不同的名称。第四条跳过第一条匹配，依次返回 `parse` 和 `parse_url`。

最后一条命令创建 `examples/symbols.html`。用浏览器打开，按 `/` 聚焦搜索框，输入 `parse query.c`，将种类选为 `f`。表中应只剩 `src/query.c:9`。在搜索框里按 `Esc` 清空条件。

### 读取 JSON Lines 索引

```sh
moon run cmd/main -- stats examples/demo.jsonl --input-format json
moon run cmd/main -- find examples/demo.jsonl par --input-format json --prefix --kind function --locations --jsonl
```

`--input-format json` 读取 [Ctags JSON Lines](https://docs.ctags.io/en/latest/man/ctags-json-output.5.html)，`--jsonl` 控制查询结果逐行输出。两者可以单独使用。Ctags JSON 使用 `path`、`pattern` 等字段，函数类型通常写作 `function`。MoonReadtags 的结果使用 `file`、`address` 等字段，两种格式的字段名不同。

生成这类索引需要带 `+json` 的 Universal Ctags。下面的命令在仓库根目录执行，会附上行号、语言和签名。

```sh
ctags --options=NONE --output-format=json --fields=+nlS -f _build/functions.jsonl examples/src/config.c examples/src/query.c examples/src/url.c
moon run cmd/main -- list _build/functions.jsonl --input-format json --kind function --field file=
```

使用 Ctags 6.2.1 时，以上查询只返回两个文件局部的 `parse` 函数，分别在 `config.c` 第 5 行和 `query.c` 第 9 行。

## 在编辑器中跳转和补全

加上 `--locations` 可得到精简的 JSON 记录。名称、文件及类型保持原值，`line` 是从 1 开始的整数。只有搜索模式时省略 `line`，编辑器可继续展示候选。该选项可以与 `--jsonl` 合用。

```sh
moon run cmd/main -- find examples/demo.tags par --prefix --ignore-case --kind f --locations --jsonl
```

```jsonl
{"name":"parse","file":"src/config.c","kind":"f","line":5}
{"name":"parse","file":"src/query.c","kind":"f","line":9}
{"name":"parse_url","file":"src/url.c","kind":"f","line":5}
```

### 保持进程运行

运行 `moon run cmd/main -- serve examples/demo.tags`，在同一个终端逐行输入以下请求。进程会依次返回当前文件的定义、前两个补全候选和索引统计。关闭标准输入即可退出。

```jsonl
{"id":1,"name":"parse","file":"src/query.c"}
{"id":2,"name":"par","prefix":true,"ignore_case":true,"kind":"f","limit":2}
{"id":3,"op":"stats"}
```

索引改变后输入 `{"op":"reload"}`。若新文件读取或解析失败，仍可继续查询旧索引。请求字段、返回值和错误处理详见[协议说明](https://github.com/LING71671/MoonReadtags/blob/v0.2.1/PROTOCOL.md)。

### 在 Neovim 中试用

[Neovim 示例](examples/neovim.lua) 使用 Neovim 0.12.2 测试，只为当前缓冲区注册命令和插入模式按键，无需安装插件。从仓库根目录启动。

```sh
moon build --target wasm
nvim -u NONE examples/src/query.c
```

1. 输入 `:luafile examples/neovim.lua`，再输入 `:ReadtagsDefinition parse`。光标会跳到当前文件第 9 行。省略名称时使用光标下的单词。
2. 在新行输入 `PaR`，依次按 `Ctrl-X`、`Ctrl-U`。菜单保留两个来自不同文件的 `parse` 和一个 `parse_url`，可用 `Ctrl-N`、`Ctrl-P` 切换。
3. 按 `Esc` 回到普通模式。`:ReadtagsReload` 重载索引，`:ReadtagsStop` 结束子进程。下次查询会自动重启。隐藏或卸载当前缓冲区时也会结束子进程。用 `:q!` 退出并放弃临时输入。

示例复用一个 Wasm 子进程，同步等待每次请求，超时为 5 秒。跳转仅在当前文件有唯一、有效的匹配行时执行。大型编辑器插件可以异步调用原生程序，或直接复用 MoonBit 库。

### 按扩展字段消除歧义

当索引中有多个同名函数时，可以组合语言、行号等扩展字段。下面这条命令只返回 `src/query.c` 中的 `parse`。

```sh
moon run cmd/main -- find examples/sorted.tags parse --sorted --field language=C --field line=9
```

`list` 和 `find` 支持重复使用 `--field KEY=VALUE`，每个键只能指定一次。所有条件都须满足，随后才应用分页。值按解码后的文本精确匹配，`--ignore-case` 只影响符号名。缺少字段时不会命中。例如，`--field file=` 只选出带空值 `file:` 标记的文件局部符号，`--file PATH` 则按源文件路径过滤。匹配种类请使用 `--kind`。生成索引时可用 `ctags --fields=+ln` 加入语言和行号。

### 从搜索模式定位到行

有些索引只有搜索地址。下面的命令为示例源文件生成不带 `line` 字段的索引，使用折叠排序进行查询，再从源码补全第 9 行。

```sh
ctags --options=NONE --fields=-n --excmd=pattern --sort=foldcase -f _build/pattern.tags examples/src/query.c
moon run cmd/main -- find _build/pattern.tags PARSE --sorted --ignore-case --locations --resolve-sources .
```

`--resolve-sources DIR` 只在需要补全行号时读取当前页涉及的源码，根目录应与索引中的相对路径对应。完整行 `/^…$/` 和截断前缀 `/^…/` 都按字面匹配。找不到或匹配多行时省略 `line`。该选项可用于 `--locations` 和 `serve`。内嵌源码的 HTML 会自动执行同样的定位。

## 在 zlib 里查找 deflateInit2_

以下命令从项目根目录开始，需要 Git 和 Universal Ctags。首次下载 [zlib 1.3.1](https://github.com/madler/zlib/tree/v1.3.1) 后即可离线生成索引并检索。若已有该版本的干净源码目录，可跳过下载并替换路径。

```sh
git clone --depth 1 --branch v1.3.1 https://github.com/madler/zlib.git _build/zlib
cd _build/zlib
ctags --options=NONE --languages=C --fields=+nlS --sort=yes -R -f ../zlib.tags .
cd ../..
moon run cmd/main -- stats _build/zlib.tags
moon run cmd/main -- find _build/zlib.tags deflateInit2_ --sorted
moon run cmd/main -- list _build/zlib.tags --html https://github.com/madler/zlib/blob/v1.3.1 > _build/zlib.html
```

用 Universal Ctags 6.2.1 递归处理该版本中的 41 个 C 源文件，可得到 1,114 条定义和 904 个不同名称。打开 `_build/zlib.html` 搜索 `deflateInit2_`，函数链接应指向 [deflate.c 第 379 行](https://github.com/madler/zlib/blob/v1.3.1/deflate.c#L379)。页面检索可离线使用，访问 GitHub 源码链接需要联网。Ctags 版本或输入文件范围变化可能影响统计值。

### 在单个 HTML 文件中离线阅读源码

要在没有网络和源码目录的电脑上演示，生成页面时加上 `--embed-sources`，指定生成索引时的工作目录。

```sh
moon run cmd/main -- list _build/zlib.tags --html https://github.com/madler/zlib/blob/v1.3.1 --embed-sources _build/zlib > _build/zlib-offline.html
```

打开 `_build/zlib-offline.html`，搜索 `deflateInit2_ deflate.c`，种类选 `f`。点击 **Code** 查看高亮的第 379 行。每页显示 100 行，点击 **Definition** 回到定义，按 `Esc` 关闭源码并保留筛选条件。缺少行号或行号超出文件范围时，页面会提示原因。

搜索也会匹配索引里的函数签名、语言和作用域。例如输入 `deflateInit2_ windowBits` 即可按参数查找这个函数。按 `/` 聚焦搜索框，只剩一条带源码的结果时可按回车打开。点击 **Reset** 清空条件。页面用浏览器的 `toLowerCase()` 做分词子串检索，命令行的符号匹配规则见下文。

**分享前请核对文件内容和分发许可。** 默认页面只包含索引和链接。启用内嵌后，筛选和分页决定选中哪些文件，每个文件的**全部内容**都会写入页面，包括未命中的代码和注释。只对可信索引和源码目录使用此选项。命令行按规范化后的相对路径去重，接受总计不超过 16 MiB 的 UTF-8 普通文件。遇到绝对路径、`..`、符号链接、缺失文件或含 NUL 的内容时会报错并停止生成。

## 行为与边界

- 默认读取传统 tags 文件。`list`、`find` 和 `stats` 可用 `-` 从标准输入读取索引。`list` 和 `find` 可以组合 `--file` 与 `--kind`，按实际存储的值精确匹配。`--prefix`、`--ignore-case` 和 `--sorted` 只用于 `find`。若名称以 `--` 开头，可用 `find TAGS -- NAME`。
- 每个选项只能指定一次，`--field` 可用不同的键重复指定。`--offset` 跳过命中记录，范围为 0 到 2147483647。`--limit` 限制条数，范围为 1 到 2147483647。两者只接受十进制数字。`serve` 协议另有每页 1000 条的上限。
- 传统格式跳过 `!_` 开头的伪标签。扩展值支持制表符、换行、回车和反斜杠的传统转义，声明 `!_TAG_OUTPUT_MODE=u-ctags` 时还会解码控制字符和十六进制字节。仅在同时声明 `!_TAG_OUTPUT_FILESEP=slash` 时解码路径中的转义，以免误读 Windows 路径。地址只作为数据返回，绝不执行 Ex 命令。
- 默认顺序扫描至文件末尾，检查格式后才写出 JSON 数组或 HTML。结果集占用内存，查大文件时可限制页长。`--jsonl` 分批输出，每行一个对象，遇到后续格式错误时可能已输出前面的记录。`stats` 统计不同名称和路径时需要保留去重集合。
- 顺序扫描、库查询和 `serve` 忽略大小写时按 Unicode 18.0 默认完整大小写折叠比较符号名。例如 `Straße` 和 `STRASSE` 匹配。前缀也在折叠后比较。不做 Unicode 规范化或特定语言的大小写转换，文件名、种类和扩展值始终精确匹配。
- `find --sorted` 支持传统索引的 `!_TAG_FILE_SORTED` 值 `1`（字节序）和 `2`（Ctags 的 ASCII 折叠序）。与 `--ignore-case` 合用时需要值 `2`。它信任生成器的排序声明，直接比较磁盘上的名称字节，跳过未访问区域。查询名称限 ASCII 字母、数字与 `_.$:-`。需要非 ASCII 大小写匹配、查询手工转义的标识符（如用 `\x41` 表示 `A`）、读取 JSON 或完整校验时请省略 `--sorted`。
- `--html .` 按 HTML 文件所在目录创建相对链接，须把页面放在源码根目录才能打开对应文件。也可传入某个版本的 HTTPS 源码目录，例如 `https://github.com/madler/zlib/blob/v1.3.1`。绝对路径和含 `..` 的路径只显示文字。示例链接指向随附的 C 文件，本地浏览器是否定位到行号取决于其对 `#L` 锚点的支持。
- 源码链接优先使用有效的 `line` 字段，其次使用数字地址或 `ctags --excmd=combine` 生成的组合地址中的行号。例如，`12;/^int main(void)$/` 对应 `#L12`。没有可靠行号时，链接指向文件。
- `--resolve-sources` 与 `--embed-sources` 采用相同的路径和 16 MiB 总量限制。指定的根目录本身和索引路径中的各级目录、文件都不能是符号链接。仅使用可信、读取期间保持不变的源码树，根目录的上级路径也须可信。相对路径统一使用 `/` 分隔，跳过空段及 `.`，拒绝目录结尾、控制字符、冒号及以空格或点结尾的文件名或目录名，避免 Windows 路径别名。常驻进程按需缓存已读源码的行索引，成功重载后清空缓存。
- 输入应为 UTF-8。Ctags JSON 每行应为一个带 `_type` 的对象，`ptag` 会被跳过。`tag` 记录需要非空字符串 `name` 和 `path`。`line` 可用 1 到 2147483647 的整数或对应的十进制数字串，`file` 为布尔值，`pattern` 为字符串或 `false`。普通扩展值接受字符串、整数和布尔值，保留为文本。拒绝重复的 JSON 键、空字段名和记录文本中的 NUL。暂不解析 Emacs TAGS。

可用 `moon run cmd/main -- help` 查看命令帮助，`moon run cmd/main -- --version` 查看版本。无效的启动参数或索引输入会导致非零退出码，错误写入标准错误流。`serve` 启动后的单次请求错误通过响应返回。

## 如何验证

单元测试和文档示例仅需 MoonBit。命令行对照测试还需要 Python 3、Universal Ctags 和随它提供的 `readtags`，三者均需在 PATH 中。若系统使用 `python3` 命令，请替换下文的 `python`。

要验证发布版的安装步骤，联网运行 `python tests/verify_install.py`。它在临时目录建立独立模块，从 Mooncakes 安装上文指定的版本，并运行 README 和 API 文档中的示例。加上 `--native` 会同时验证 Wasm 和原生后端。发布前可先执行 `moon package`，再运行 `python tests/verify_install.py --local` 检查本地压缩包。

要验证本地源码和命令行工具，运行以下命令。

```sh
moon fmt --check
moon check --deny-warn
moon test --deny-warn
moon build --target wasm --deny-warn
python tests/verify_cli.py
```

脚本为临时 C 文件生成索引，将列举、精确匹配、前缀匹配和忽略大小写查询的结果与 `readtags` 对照。另有覆盖跨块长字段、UTF-8、CRLF、重复名称、BOM、分页和进程重载的用例。

可再用 Neovim 0.12.2 和本机 Chrome 或 Chromium 验证交互。浏览器脚本也接受 `--browser` 指定可执行文件。

```sh
nvim --headless -u NONE -i NONE -n -l tests/verify_neovim.lua
python tests/verify_browser.py
```

如已下载上面的 zlib 源码，可再运行以下命令。脚本在临时目录里生成索引，不改动源码。它核对统计和源码链接，并对 `deflate`、`inflate`、`gz`、`adler`、`crc`、`zlib` 六组前缀检查顺序扫描与二分查找的完整结果是否一致，再与 `readtags` 对照名称、文件及顺序。

```sh
python tests/verify_cli.py --zlib _build/zlib
```

有原生编译环境时，还可验证 release 可执行文件。若构建输出路径不同，请使用 `moon build` 打印的路径。

```sh
moon test --target native --deny-warn
moon build --target native --release --deny-warn
python tests/verify_cli.py --binary ./_build/native/release/build/cmd/main/main.exe
```

传入 `--zlib _build/zlib` 时，验证脚本还会核对内嵌的 41 份源码与每个 **Code** 按钮的目标位置，随后移除显式行号，检查从源码恢复的位置是否正确。换行符按平台统一后比较。

[GitHub Actions 工作流](https://github.com/LING71671/MoonReadtags/blob/main/.github/workflows/ci.yml) 在主分支推送和拉取请求时检查格式、警告及生成的接口文件。它在四个库目标上运行调试和发布测试，报告覆盖率，构建 Wasm 和 Native 命令行工具并分别执行 zlib 对照，另有独立模块安装、Neovim 和浏览器交互测试。也可以手动触发。

## 比较查询耗时

完成上面的原生 release 构建后，运行以下命令。测试只需 Python 标准库，使用临时目录，不依赖 zlib 或 Ctags。

```sh
python tests/bench_lookup.py --repeat 5 --session
```

脚本生成 25 万条按名称排序的记录，每个名称有四处定义。三组查询分别返回 4 条同名定义、跳过前 4 条后的 20 条前缀匹配和空结果。每组检查预期地址和两种模式的输出字节。两种模式各预热一次，随后交替运行，报告包含进程启动、读取和输出在内的耗时中位数，单位为毫秒。文件缓存和系统负载会影响结果。顺序扫描还会校验剩余记录，`--sorted` 则依赖正确的排序声明。

`--session` 另外测量 `serve` 从启动到首次返回结果的耗时，再单独报告同一进程内各组请求的耗时中位数，包含标准输入输出通信和 JSON 解码。

## 参考与许可

项目代码和仓库自带示例采用 [Apache-2.0](LICENSE)。解析、查询、位置恢复和页面生成均使用 MoonBit 独立实现。传统格式依据 [tags 文件格式](https://docs.ctags.io/en/latest/man/tags.5.html) 和 [Ctags 客户端指南](https://docs.ctags.io/en/latest/man/ctags-client-tools.7.html)。`examples` 里的索引对应同目录下的示例 C 源文件和头文件。

| 上游项目或数据 | 许可 | 使用范围 |
| --- | --- | --- |
| [Universal Ctags 6.2.1](https://github.com/universal-ctags/ctags/tree/v6.2.1) | 项目 [GNU GPL v2](https://github.com/universal-ctags/ctags/blob/v6.2.1/COPYING) | 参考格式和查询行为。测试通过外部进程调用 `ctags` 生成索引、调用 `readtags` 对照结果。未移植、链接或打包上游 C 代码 |
| [zlib 1.3.1](https://github.com/madler/zlib/tree/v1.3.1) | 根目录 [zlib 许可](https://github.com/madler/zlib/blob/v1.3.1/LICENSE)，部分文件另有声明 | 复现和集成测试时单独下载，作为真实索引输入。模块不含 zlib 源码或其生成的索引 |
| [moonbitlang/core](https://github.com/moonbitlang/core) | [Apache-2.0](https://github.com/moonbitlang/core/blob/main/LICENSE) 及 [NOTICE](https://github.com/moonbitlang/core/blob/main/NOTICE) | 使用工具链随附的标准库，无其他 Mooncakes 模块依赖 |
| [Unicode 18.0.0](https://www.unicode.org/Public/18.0.0/ucd/CaseFolding.txt) | [Unicode License v3](UNICODE-LICENSE.txt) | C 和 F 映射生成 `casefold_data.mbt`，许可原文随包提供 |
| [Neovim 0.12.2](https://github.com/neovim/neovim/tree/v0.12.2) | [Apache-2.0 和部分 Vim 许可](https://github.com/neovim/neovim/blob/v0.12.2/LICENSE.txt) | 外部运行示例和无界面交互测试 |
| [actions/checkout](https://github.com/actions/checkout) | [MIT](https://github.com/actions/checkout/blob/d23441a48e516b6c34aea4fa41551a30e30af803/LICENSE) | 仅在 GitHub Actions 中检出本仓库和 zlib |

上游的 [readtags 命令文件](https://github.com/universal-ctags/ctags/blob/v6.2.1/extra-cmds/readtags-cmd.c) 和 [libreadtags 读取文件](https://github.com/universal-ctags/ctags/blob/v6.2.1/libreadtags/readtags.c) 各自标有公有领域声明。该声明只涉及相应文件。分发自编译程序时，请核对所用版本的运行时和 core 随附的许可与声明。分发含第三方源码的 HTML 前，请逐个核对内嵌文件的许可并保留相应声明，尤其要检查 zlib 的 `contrib` 和源文件所指向的头文件。

构建和运行无需联网下载 Unicode 数据。要复核折叠表，可将原始 `CaseFolding.txt` 保存到仓库外，执行 `python tools/generate_casefold.py 文件路径`、`moon fmt` 和 `git diff --exit-code -- casefold_data.mbt`。脚本会先核对原始文件的 SHA-256。
