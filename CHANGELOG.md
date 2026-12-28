# MoonReadtags 版本记录

## 0.2.1

- 使用 MoonBit 1.0.0-rc3 和同版 core。公开库接口保持不变。CI 覆盖四个库目标和两个命令行目标，并独立安装、核对源码包。
- 识别 `!_JSON_OUTPUT_VERSION` 等伪标签，修正不完整元数据下的 Windows 文件名和传统扩展字段转义。路径解码需要同时声明 `u-ctags` 和 `slash`。
- 顺序查询及 `Index` 按 Unicode 18.0 默认完整大小写折叠匹配符号名。`--sorted` 仍依赖 Ctags 的字节序或 ASCII 折叠序。
- 修正单独 CR 换行的定位和源码显示。检查根目录链接、Windows 路径别名和 HTTPS 地址。已读入但解码失败的文件同样计入 16 MiB 用量。
- 拒绝重复选项、无效分页数字、空扩展字段名和 NUL。只在 `find` 上使用 `--prefix` 或 `--ignore-case`。名称以 `--` 开头时请写作 `find TAGS -- NAME`。`serve` 收到错误请求后仍会处理下一行。

## 0.2.0

### 编辑器和库

- `Index` 复用名称排序表，`search` 返回按输入顺序排列的 `Page`。同名定义分别保留，分页在过滤后执行。
- `serve` 通过标准输入输出逐行接受查询、统计和重载请求。重载失败时，原先的索引仍可用。Neovim 示例在同一缓冲区复用进程。
- `Source::locate` 和命令行的 `--resolve-sources` 能从完整行或截断前缀恢复缺失的行号。匹配不唯一时不选择任何一行。

### Ctags 兼容性

- 新增 `parse_jsonl`、`Reader::json_lines()` 和 `--input-format json`，可读取 Universal Ctags JSON Lines，包括作用域、签名和文件局部标记。
- `find --sorted` 支持 `ctags --sort=foldcase` 生成的索引。对这类文件可以同时使用 `--ignore-case` 和 `--prefix`。

### 离线检索

- 页面展示并检索语言、作用域和签名。只有一条带内嵌源码的结果时可按回车查看定义，使用 **Reset** 复位筛选。
- 内嵌源码时自动尝试补全行号。命令行读源文件仍需显式指定源码目录。

### 从 0.1.0 升级

保留原有公开函数签名。默认读取传统 tags，原有 `--jsonl` 仍表示逐条输出查询结果。新增的常驻进程和源码读取均按需启用。完整接入方式见 [README](https://github.com/LING71671/MoonReadtags/blob/v0.2.0/README.md) 和[编辑器协议](https://github.com/LING71671/MoonReadtags/blob/v0.2.0/PROTOCOL.md)。

## 0.1.0

首次发布。支持传统 tags 解析、名称和扩展字段过滤、JSON 输出、字节序二分查找、编辑器位置记录和离线 HTML 源码页。
