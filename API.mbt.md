# 在 MoonBit 里查询符号

在能解析本模块依赖的项目中，把 `"LING71671/readtags"` 加入调用方 `moon.pkg` 的 `import` 列表。下文使用默认别名 `@readtags`。在本仓库根目录运行 `moon test API.mbt.md` 即可单独执行这些示例。

## 按文件定位同名函数

`parse` 接收完整的 tags 文本，保留原有顺序和同名定义。调用方可以缓存解析结果，多次用 `query` 查找。名称默认区分大小写，`file` 和 `kind` 始终精确匹配。生成器既可能写出 `f`，也可能写出 `function`。

```mbt check
///|
test "jump to a definition in the current file" {
  let tags = @readtags.parse(
    "parse\tsrc/config.c\t5;\"\tf\tlanguage:C\nparse\tsrc/query.c\t9;\"\tf\tlanguage:C\tfile:\n",
  )
  let matches = @readtags.query(tags, "parse", file="src/query.c", kind="f", fields={
    "language": "C",
    "file": "",
  })
  assert_eq(matches.length(), 1)
  let place = matches[0].location()
  assert_eq(place.file, "src/query.c")
  assert_eq(place.line, Some(9))
  assert_eq(matches[0].source_line(), Some(9))
  assert_eq(matches[0].source_url("."), Some("./src/query.c#L9"))
  assert_eq(@readtags.stats(tags).symbols, 1)
}
```

`query` 和 `Filter` 的 `fields` 参数要求所有指定的扩展字段都存在且值完全相同。上面的 `file="src/query.c"` 限定源码路径，`fields` 中的 `"file": ""` 则要求记录带有文件局部符号标记 `file:`。两项条件各自独立。构造 `Filter` 时会复制条件，后续修改原映射不影响已有筛选器。

`location()` 将一条定义转换为适合编辑器的 `Location`，保留名称、文件、种类和可选行号。`source_line()` 优先读取 `fields["line"]` 中有效的正整数，随后尝试数字地址或组合地址。只有搜索模式时返回 `None`。可以把 `address` 原样交给调用方展示，切勿将它作为命令执行。

## 边读边筛选补全候选

给每份索引创建一个 `Reader`，按顺序传入去掉 LF 的完整行，包括开头的元数据。读取文件时可以直接消费行迭代器。这里用一个短字符串模拟输入。空行、元数据和未命中行都返回 `None`。解析失败会抛出包含行号的错误。

```mbt check
///|
test "collect function candidates as lines arrive" {
  let input = "!_TAG_OUTPUT_MODE\tu-ctags\t/extended/\nParser\tparser.h\t6\ts\nparse\ta.c\t5\tf\nparse_url\tb.c\t7\tf"
  let filter = @readtags.Filter("PAR", prefix=true, ignore_case=true, kind="f")
  let reader = @readtags.Reader()
  let counter = @readtags.Counter()
  for line in input.split("\n") {
    if reader.line(line, filter~) is Some(tag) {
      counter.add(tag)
    }
  }
  let report = counter.report()
  assert_eq(report.definitions, 2)
  assert_eq(report.files, 2)
  assert_eq(report.by_kind["f"], 2)
}
```

`Counter` 只统计传给 `add` 的记录。它会保留不同名称和文件的集合。只需要逐项显示候选时，可以直接处理命中的 `tag`，省去计数器。

## 读取 Ctags JSON Lines

用 `parse_jsonl` 读取 `ctags --output-format=json` 生成的整个索引，或用 `Reader::json_lines()` 逐行输入。两者都跳过 `ptag` 元数据，保留长类型名和文件顺序。布尔字段 `file: true` 对应传统 tags 的空值标记 `file:`。

```mbt check
///|
test "read Ctags JSON Lines one definition at a time" {
  let line =
    #|{"_type":"tag","name":"parse","path":"src/query.c","line":9,"kind":"function","file":true}
  let reader = @readtags.Reader::json_lines()
  let filter = @readtags.Filter("par", prefix=true, kind="function", fields={
    "file": "",
  })
  let tag = reader.line(line, filter~).unwrap()
  assert_true(@readtags.parse_jsonl(line) == [tag])
  assert_eq(tag.location().line, Some(9))
}
```

## 为文档生成源码链接

`source_url` 接收相对根目录 `.` 或 HTTPS 源码目录。对绝对路径和含 `..` 的文件名返回 `None`。无效根目录会抛出错误。`html_index` 可直接生成一份包含搜索框和筛选器的完整页面。

```mbt check
///|
test "build a versioned source link and an offline index" {
  let tags = @readtags.parse(
    "deflateInit2_\t./deflate.c\t/^int ZEXPORT deflateInit2_(/;\"\tf\tline:379",
  )
  let root = "https://github.com/madler/zlib/blob/v1.3.1"
  let url = root + "/deflate.c#L379"
  assert_eq(tags[0].source_url(root), Some(url))
  assert_true(@readtags.html_index(tags, root).contains(url))
}
```

## 选择要随页面分发的源码

`project_path()` 统一路径分隔符并去掉 `./`，保留未编码的文件名。它只检查路径文本，不读取磁盘。把允许分享的源码按这个相对路径放进 `sources`。只有与页面记录对应的文件会被完整嵌入，同一路径只存一份。没有提供内容的文件仍保留原链接。

```mbt check
///|
test "include selected source text in an offline page" {
  let tags = @readtags.parse("sum\t./src/math.c\t1\tf")
  assert_eq(tags[0].project_path(), Some("src/math.c"))
  let page = @readtags.html_index(tags, ".", sources={
    "src/math.c": "int sum(int a, int b) { return a + b; }",
  })
  assert_true(page.contains("return a + b;"))
  assert_true(page.contains("./src/math.c#L1"))
}
```
