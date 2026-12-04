只返回文字。每行一条：条目的 id，一个空格，然后是 0 或 1。1 是命中 except，0 是没命中。不要写文件，不要调用工具。

只判断这条是否命中后面的 except。满足任意一条就是命中。

`except` 是列表。每一项只有 `field` 和 `desc`。`field` 只能是 `categories`、`title`、`description`、`url`、`author`。`desc` 是一句短描述，只根据这一个字段判断。

下一段是 except，再下一段是这批条目的 JSON。例子只说明行的形状，不要照抄例子里的 id：

entry-id 1
entry-id 0
