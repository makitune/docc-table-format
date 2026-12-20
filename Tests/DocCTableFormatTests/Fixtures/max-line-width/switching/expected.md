# Switching at a limit of 20 columns

A line of exactly 20 columns stays spaced:

| n   | d          |
| --- | ---------- |
| a   | 1234567890 |

A line of 21 columns becomes tight:

|n  |d          |
|---|-----------|
|a  |12345678901|

Full width text counts twice:

|名前|説明          |
|----|--------------|
|項目|全角の長い説明|

A table stays tight even if it is still too long:

|name|description                        |
|----|-----------------------------------|
|a   |a description longer than the limit|

Spans and empty cells:

|a  |b       |c          |
|---|--------|-----------|
|a long span||1          |
|x          ||a long cell|
