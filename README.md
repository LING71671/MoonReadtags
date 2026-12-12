# MoonReadtags · Universal Ctags 符号查询

代码库里常有多个同名函数。给 MoonReadtags 一个已有的 tags 文件，它会按文件、种类和名称筛选定义，保留匹配顺序、源位置及扩展字段，输出可供编辑器或脚本消费的 JSON。

## 运行示例

模块 `LING71671/readtags`。已用 MoonBit 1.0.0-rc1 验证 Wasm 与 Windows 原生后端。在项目根目录运行以下命令。

```sh
moon run cmd/main -- find examples/demo.tags parse --file src/query.c
moon run cmd/main -- find examples/demo.tags par --prefix --ignore-case --kind f
moon run cmd/main -- stats examples/demo.tags
```

第一条只返回 `src/query.c` 中名为 `parse` 的函数，地址是 `9`。第二条返回三个函数。统计结果有 4 条定义、4 个文件和 3 个不同的符号。

## 行为与边界

- 读取以制表符分隔的传统 tags 文件。`list`、`find` 可以组合 `--file` 与 `--kind`，按实际存储的值精确匹配。
- 识别 `!_TAG_OUTPUT_MODE` 与 `!_TAG_OUTPUT_FILESEP`，按生产者声明处理扩展转义，同时保留 Windows 路径。地址只作为数据返回，绝不执行 Ex 命令。
- 整份索引在内存中扫描。没有使用磁盘二分查找，暂不读取 JSON Lines、Emacs TAGS 或非 UTF-8 编码。找不到符号会返回空数组，格式错误会报告行号。

完整命令帮助可用 `moon run cmd/main -- --help` 查看。无效参数或输入返回非零退出码，错误写入标准错误流。

## 如何验证

```sh
moon check --deny-warn
moon test --deny-warn
moon build --target wasm --deny-warn
python tests/verify_cli.py
```

验证脚本用 Universal Ctags 构建两个 C 文件的索引，再将列表、精确匹配、前缀匹配和忽略大小写四种查询结果逐项与 `readtags` 比对。需要 Python 3、`ctags` 和 `readtags`。 验证脚本仅用于测试，日常使用无需 Python。原生环境可另跑 `moon test --target native --deny-warn`。

## 参考与许可

按 [tags 文件格式](https://docs.ctags.io/en/latest/man/tags.5.html) 和 [Ctags 客户端指南](https://docs.ctags.io/en/latest/man/ctags-client-tools.7.html) 实现。[Universal Ctags](https://github.com/universal-ctags/ctags) 用于外部对照。

主要逻辑由 MoonBit 实现，示例数据随仓库提供。项目采用 [Apache-2.0](LICENSE)。
