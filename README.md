# MoonReadtags · Universal Ctags 符号查询

MoonReadtags 用 MoonBit 读取 Universal Ctags 索引，按文件、种类和名称筛选同名定义。编辑器可以用结果跳转和补全，文档工具可以生成一份可离线搜索和阅读源码的 HTML 页面。

## 在 MoonBit 项目中使用

在调用方的模块根目录安装 [LING71671/readtags](https://mooncakes.io/docs/LING71671/readtags@0.1.0)。对应的源码保存在签名标签 [v0.1.0](https://github.com/LING71671/MoonReadtags/tree/v0.1.0)。

```sh
moon add LING71671/readtags@0.1.0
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

[MoonBit 调用示例](https://github.com/LING71671/MoonReadtags/blob/main/API.mbt.md) 还演示了如何按扩展字段过滤、逐行收集补全候选和生成离线页面。这些示例均由 `moon test` 执行。

## 在仓库中运行命令行工具

安装 [MoonBit 工具链](https://www.moonbitlang.com/download) 后，在 [MoonReadtags 仓库](https://github.com/LING71671/MoonReadtags) 根目录运行以下命令。仓库已附带示例索引，无需安装 Ctags。已用 MoonBit `1.0.0-rc1+3c0520448` 在 Windows 和 Linux 上验证 Wasm 与原生后端。输出重定向请使用新路径。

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

[Neovim 示例](examples/neovim.lua) 使用 Neovim 0.12.2 测试，只为当前缓冲区注册命令和插入模式按键，无需安装插件。从仓库根目录启动。

```sh
moon build --target wasm
nvim -u NONE examples/src/query.c
```

1. 输入 `:luafile examples/neovim.lua`，再输入 `:ReadtagsDefinition parse`。光标会跳到当前文件第 9 行。省略名称时使用光标下的单词。
2. 在新行输入 `PaR`，依次按 `Ctrl-X`、`Ctrl-U`。菜单保留两个来自不同文件的 `parse` 和一个 `parse_url`，可用 `Ctrl-N`、`Ctrl-P` 切换。用 `:q!` 退出示例并放弃临时输入。
3. 要自动验证，在终端运行 `nvim --headless -u NONE -i NONE -n -l tests/verify_neovim.lua`。它检查两个源文件的跳转位置、候选菜单和实际插入的文字。

示例使用随仓库提供的小型索引，同步调用 Wasm 命令行工具。跳转仅在当前文件有唯一、有效的匹配行时执行。完整应用可以异步调用原生程序，或直接复用 MoonBit 库。

### 按扩展字段消除歧义

当索引中有多个同名函数时，可以组合语言、行号等扩展字段。下面这条命令只返回 `src/query.c` 中的 `parse`。

```sh
moon run cmd/main -- find examples/sorted.tags parse --sorted --field language=C --field line=9
```

`list` 和 `find` 支持重复使用 `--field KEY=VALUE`，每个键只能指定一次。所有条件都须满足，随后才应用分页。值按解码后的文本精确匹配，`--ignore-case` 只影响符号名。缺少字段时不会命中。例如，`--field file=` 只选出带空值 `file:` 标记的文件局部符号，`--file PATH` 则按源文件路径过滤。匹配种类请使用 `--kind`。生成索引时可用 `ctags --fields=+ln` 加入语言和行号。

## 在 zlib 里查找 deflateInit2_

以下命令从项目根目录开始，需要 Git 和 Universal Ctags。首次下载 [zlib 1.3.1](https://github.com/madler/zlib/tree/v1.3.1) 后即可离线生成索引并检索。若已有该版本的干净源码目录，可跳过下载并替换路径。

```sh
git clone --depth 1 --branch v1.3.1 https://github.com/madler/zlib.git _build/zlib
cd _build/zlib
ctags --options=NONE --languages=C --fields=+n --sort=yes -R -f ../zlib.tags .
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

打开 `_build/zlib-offline.html`，搜索 `deflateInit2_ deflate.c`，种类选 `f`。点击 **Code** 在页面内查看高亮的第 379 行。每页显示 100 行，点击 **Definition** 回到定义，按 `Esc` 关闭源码并保留筛选条件。缺少行号或行号超出文件范围时，页面会提示原因。

**分享前请核对文件内容和分发许可。** 默认页面只包含索引和链接。启用内嵌后，筛选和分页决定选中哪些文件，每个文件的**全部内容**都会写入页面，包括未命中的代码和注释。只对可信索引和源码目录使用此选项。命令行按规范化后的相对路径去重，接受总计不超过 16 MiB 的 UTF-8 普通文件。遇到绝对路径、`..`、符号链接、缺失文件或含 NUL 的内容时会报错并停止生成。

## 行为与边界

- 读取以制表符分隔的传统 tags 文件。`list`、`find` 可以组合 `--file` 与 `--kind`，按实际存储的值精确匹配。`--offset` 跳过指定数量的匹配记录，`--limit` 限制返回条数，`-` 表示标准输入。
- 识别 `!_TAG_OUTPUT_MODE` 与 `!_TAG_OUTPUT_FILESEP`，按生产者声明处理扩展转义，同时保留 Windows 路径。地址只作为数据返回，绝不执行 Ex 命令。
- 默认顺序扫描至文件末尾，检查格式后才写出 JSON 数组或 HTML。结果集占用内存，查大文件时可限制页长。`--jsonl` 分批输出，每行一个对象，遇到后续格式错误时可能已输出前面的记录。`stats` 统计不同名称和路径时需要保留去重集合。
- `find --sorted` 只适用于带 `!_TAG_FILE_SORTED` 值 `1` 的可定位文件，使用字节顺序二分查找。它信任生成器的排序声明，跳过未访问区域。适合区分大小写的英文标识符和前缀，支持数字与 `_.$:-`。大小写折叠排序、非 ASCII 名称和完整校验请省略此选项。
- `--html .` 按 HTML 文件所在目录创建相对链接，须把页面放在源码根目录才能打开对应文件。也可传入某个版本的 HTTPS 源码目录，例如 `https://github.com/madler/zlib/blob/v1.3.1`。绝对路径和含 `..` 的路径只显示文字。示例链接指向随附的 C 文件，本地浏览器是否定位到行号取决于其对 `#L` 锚点的支持。
- 源码链接优先使用有效的 `line` 字段，其次使用数字地址或 `ctags --excmd=combine` 生成的组合地址中的行号。例如，`12;/^int main(void)$/` 对应 `#L12`。只有搜索模式时，链接指向文件。
- 输入应是 UTF-8 的传统 tags 文本。JSON Lines 仅作为输出格式，暂不解析 Emacs TAGS。

完整命令帮助可用 `moon run cmd/main -- help` 查看。无效参数或输入返回非零退出码，错误写入标准错误流。

## 如何验证

单元测试和文档示例仅需 MoonBit。命令行对照测试还需要 Python 3、Universal Ctags 和随它提供的 `readtags`，三者均需在 PATH 中。若系统使用 `python3` 命令，请替换下文的 `python`。

要验证发布版的安装步骤，联网运行 `python tests/verify_install.py`。它在临时目录建立独立模块，从 Mooncakes 安装上文指定的版本，并用该版本运行 README 和 API 文档中的示例。加上 `--native` 会同时验证 Wasm 和原生后端。

要验证本地源码和命令行工具，运行以下命令。

```sh
moon fmt --check
moon check --deny-warn
moon test --deny-warn
moon build --target wasm --deny-warn
python tests/verify_cli.py
```

脚本为两个临时 C 文件生成索引，将列举、精确匹配、前缀匹配和忽略大小写查询的结果与 `readtags` 对照。另有覆盖跨块长字段、UTF-8、CRLF、重复名称、BOM 和分页的用例。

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

传入 `--zlib _build/zlib` 时，验证脚本还会核对内嵌的 41 份源码与本地 zlib 文件，检查每个 **Code** 按钮的目标文件和行号。换行符按平台统一后比较。

[GitHub Actions 工作流](https://github.com/LING71671/MoonReadtags/blob/main/.github/workflows/ci.yml) 在主分支推送和拉取请求时检查格式、警告及生成的接口文件，并在两个后端运行测试和 zlib 对照。也可以手动触发。

## 比较查询耗时

完成上面的原生 release 构建后，运行以下命令。测试只需 Python 标准库，使用临时目录，不依赖 zlib 或 Ctags。

```sh
python tests/bench_lookup.py --repeat 5
```

脚本生成 25 万条按名称排序的记录，每个名称有四处定义。三组查询分别返回 4 条同名定义、跳过前 4 条后的 20 条前缀匹配和空结果。每组检查预期地址和两种模式的输出字节。两种模式各预热一次，随后交替运行，报告包含进程启动、读取和输出在内的耗时中位数，单位为毫秒。文件缓存和系统负载会影响结果。顺序扫描还会校验剩余记录，`--sorted` 则依赖正确的排序声明。

## 参考与许可

按 [tags 文件格式](https://docs.ctags.io/en/latest/man/tags.5.html) 和 [Ctags 客户端指南](https://docs.ctags.io/en/latest/man/ctags-client-tools.7.html) 实现。[Universal Ctags](https://github.com/universal-ctags/ctags) 用于外部对照。

主要逻辑由 MoonBit 实现，示例数据随仓库提供。项目采用 [Apache-2.0](LICENSE)。
