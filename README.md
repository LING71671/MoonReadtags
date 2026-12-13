# MoonReadtags · Universal Ctags 符号查询

在大型代码库里查找同名定义时，MoonReadtags 可以直接读取 Universal Ctags 生成的索引，按文件、种类和名称缩小范围。结果可交给编辑器，也能生成一份可离线搜索、带源码链接的 HTML 页面。

## 运行示例

模块 `LING71671/readtags`。已用 MoonBit 1.0.0-rc1 验证 Wasm 与 Windows 原生后端。在项目根目录运行以下命令，输出重定向请使用新路径。

```sh
moon run cmd/main -- find examples/demo.tags parse --file src/query.c
moon run cmd/main -- find examples/demo.tags par --prefix --ignore-case --kind f
moon run cmd/main -- stats examples/demo.tags
moon run cmd/main -- find examples/sorted.tags par --prefix --sorted --offset 1 --limit 2
moon run cmd/main -- list examples/demo.tags --kind f --jsonl
moon run cmd/main -- list examples/demo.tags --html . > examples/symbols.html
```

第一条只返回 `src/query.c` 中名为 `parse` 的函数，地址是 `9`。第二条返回三个函数。统计结果有 4 条定义、4 个文件和 3 个不同的符号。 第四条只读有序索引中的匹配区间。最后一条创建 `examples/symbols.html`。打开后可按 `/` 聚焦搜索框，用空格分隔多个关键词，再按种类筛选。在搜索框里按 `Esc` 清空条件。

## 行为与边界

- 读取以制表符分隔的传统 tags 文件。`list`、`find` 可以组合 `--file` 与 `--kind`，按实际存储的值精确匹配。 `--offset` 跳过指定数量的匹配记录，`--limit` 限制返回条数，`-` 表示标准输入。
- 识别 `!_TAG_OUTPUT_MODE` 与 `!_TAG_OUTPUT_FILESEP`，按生产者声明处理扩展转义，同时保留 Windows 路径。地址只作为数据返回，绝不执行 Ex 命令。
- 默认顺序扫描至文件末尾，检查格式后才写出 JSON 数组或 HTML。结果集占用内存，查大文件时可限制页长。`--jsonl` 分批输出，每行一个对象，遇到后续格式错误时可能已输出前面的记录。`stats` 统计不同名称和路径时需要保留去重集合。
- `find --sorted` 只适用于带 `!_TAG_FILE_SORTED` 值 `1` 的可定位文件，使用字节顺序二分查找。它信任生成器的排序声明，跳过未访问区域。适合区分大小写的英文标识符和前缀，支持数字与 `_.$:-`。大小写折叠排序、非 ASCII 名称和完整校验请省略此选项。
- `--html .` 按 HTML 文件所在目录创建相对链接，须把页面放在源码根目录才能打开对应文件。也可传入某个版本的 HTTPS 源码目录，例如 `https://github.com/madler/zlib/blob/v1.3.1`。绝对路径和含 `..` 的路径只显示文字。示例链接指向随附的 C 文件，本地浏览器是否定位到行号取决于其对 `#L` 锚点的支持。
- 源码链接优先使用有效的 `line` 字段，其次使用数字地址或 `ctags --excmd=combine` 生成的组合地址中的行号。例如，`12;/^int main(void)$/` 对应 `#L12`。只有搜索模式时，链接指向文件。
- 输入应是 UTF-8 的传统 tags 文本。JSON Lines 仅作为输出格式，暂不解析 Emacs TAGS。

完整命令帮助可用 `moon run cmd/main -- --help` 查看。无效参数或输入返回非零退出码，错误写入标准错误流。

## 如何验证

```sh
moon check --deny-warn
moon test --deny-warn
moon build --target wasm --deny-warn
python tests/verify_cli.py
```

用 Universal Ctags 生成两个 C 文件的索引，与 `readtags` 比较结果。另有覆盖跨块长字段、UTF-8、CRLF、重复名称、BOM、二分查找与全量扫描一致性的用例。需要 Python 3、`ctags` 和 `readtags`。 验证脚本仅用于测试，日常使用无需 Python。原生环境可另跑 `moon test --target native --deny-warn`。

要对照 Windows 原生可执行文件，可再运行以下两条命令。其他系统使用本机生成的可执行文件路径。

```powershell
moon build --target native --release --deny-warn
python tests/verify_cli.py --binary ./_build/native/release/build/cmd/main/main.exe
```

## 参考与许可

按 [tags 文件格式](https://docs.ctags.io/en/latest/man/tags.5.html) 和 [Ctags 客户端指南](https://docs.ctags.io/en/latest/man/ctags-client-tools.7.html) 实现。[Universal Ctags](https://github.com/universal-ctags/ctags) 用于外部对照。

主要逻辑由 MoonBit 实现，示例数据随仓库提供。项目采用 [Apache-2.0](LICENSE)。
