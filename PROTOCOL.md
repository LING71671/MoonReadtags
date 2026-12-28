# 在编辑器中复用索引

启动 `serve` 后，通过标准输入发送请求，从标准输出逐行接收结果。索引文件由启动参数指定。服务在本机运行，不监听网络端口。进程会在标准输入关闭时退出。

```sh
moon run cmd/main -- serve examples/demo.tags
```

将下面三行逐行输入。每输入一行，程序就返回一行 JSON。第一条精确定位当前文件里的函数，后两条把三个补全候选分成两页。

```jsonl
{"id":1,"name":"parse","file":"src/query.c","kind":"f"}
{"id":2,"name":"PaR","prefix":true,"ignore_case":true,"kind":"f","limit":2}
{"id":3,"name":"PaR","prefix":true,"ignore_case":true,"kind":"f","limit":2,"offset":2}
```

示例输出如下。

```jsonl
{"items":[{"name":"parse","file":"src/query.c","kind":"f","line":9}],"has_more":false,"id":1}
{"items":[{"name":"parse","file":"src/config.c","kind":"f","line":5},{"name":"parse","file":"src/query.c","kind":"f","line":9}],"has_more":true,"id":2}
{"items":[{"name":"parse_url","file":"src/url.c","kind":"f","line":5}],"has_more":false,"id":3}
```

也可以运行 `moon run cmd/main -- serve examples/demo.jsonl --input-format json`。Ctags JSON 索引中的函数类型为 `function`，请相应修改 `kind`。请求和响应始终使用 UTF-8 JSON Lines。启动参数中的 `--input-format` 只决定如何读取索引文件。

## 请求字段

| 字段 | 类型和默认值 | 含义 |
| --- | --- | --- |
| `id` | 数字、字符串或 `null` | 可选，随响应原样返回。无法识别时返回 `null` |
| `op` | 字符串，默认 `find` | 支持 `find`、`stats` 和 `reload` |
| `name` | 字符串 | 查询时必须提供。设为空字符串并开启前缀匹配即可列举定义 |
| `prefix`、`ignore_case` | 布尔值，默认 `false` | 开启前缀匹配、忽略符号名大小写 |
| `kind`、`file` | 字符串 | 按类型和索引中保存的文件路径精确匹配 |
| `fields` | 字符串键值对象 | 键须非空，`kind` 单独传入。要求所有扩展字段完全匹配，例如 `{"language":"C","line":"9"}` |
| `offset` | 0 到 2147483647 的整数，默认 `0` | 跳过指定数量的命中结果 |
| `limit` | 1 到 1000 的整数，默认 `50` | 每页最大条数 |
| `full` | 布尔值，默认 `false` | 设为 `true` 返回含 `address` 和 `fields` 的完整记录 |

`offset` 和 `limit` 须用无符号十进制 JSON 整数字面量。字符串、小数和指数写法会被拒绝。未知字段和重复键也会产生错误响应，进程仍接收下一条请求。

结果按输入顺序排列，保留全部同名定义。默认返回名称、文件、类型和可选行号。行号从 1 开始，未知时省略。若 `has_more` 为 `true`，将本次 `items` 的长度加到 `offset` 上即可请求下一页。

## 按需读取源文件

默认只读索引。给 `serve` 加上 `--resolve-sources DIR` 后，在缺少行号时，会按当前页的搜索地址尝试定位源码。只接受唯一的字面整行或前缀匹配，保留无法确定行号的候选。`full: true` 始终返回原始索引记录。

请只使用可信且读取期间保持不变的索引和源码目录。文件须为根目录下的 UTF-8 普通文件，不允许符号链接、绝对路径或 `..`。同一进程会复用已读文件的行索引。每次加载索引后累计最多读取 16 MiB 源文件，已读入的二进制内容和无效 UTF-8 也计入用量。成功执行 `reload` 将清空缓存和用量，之后的查询重新读取所需文件。

## 更新索引和处理错误

`stats` 和 `reload` 只接受 `op` 和可选的 `id`。

```jsonl
{"id":"count","op":"stats"}
{"id":"refresh","op":"reload"}
```

- `stats` 在 `stats` 字段中返回当前索引的统计结果。
- 进程不会自动跟踪文件变化。生成器写完索引后再发送 `reload`，成功时返回新的 `definitions` 总数。新文件完整解析成功后才替换旧索引。文件缺失或格式错误时，旧的查询仍可继续使用。
- 请求格式错误时返回 `{"id":4,"error":"find requires a name"}` 这样的对象。调用方应检查 `error` 字段，不依赖具体错误文字。启动时索引不存在或无效，进程会写入标准错误并以非零状态退出。
- 复用进程会将定义保存在内存里。第一次按某种大小写规则查询时需要建立名称排序表。只查询一次很大的有序文件时，可以使用 `find --sorted`。

仓库的 [Neovim 示例](examples/neovim.lua) 展示了如何启动子进程、重组跨回调的响应、复用进程和清理资源。
