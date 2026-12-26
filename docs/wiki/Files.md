# Files

`Noglobe::Client` stores and reads files. This page has every method for files; those for links
are in [Links](Links.md).

All examples on this page continue this program, in a folder with a `customer-1842.pdf`:

```ruby
require "noglobe"

DAY = 86_400 # seconds

storage = Noglobe::Client.new(
  endpoint: "https://files.example.com",
  access_key: ENV.fetch("NOGLOBE_ACCESS_KEY"),
  secret_key: ENV.fetch("NOGLOBE_SECRET_KEY")
)
```

What each method needs the access key for, with the names from **Connect an application** in the
console:

| Method | Right | Action in the policy |
|---|---|---|
| `upload`, `upload_file` | Store files | `s3:PutObject` |
| `download`, `download_file`, `get_info`, `exists?` | Read files | `s3:GetObject` |
| `list` | List all files | `s3:ListBucket` |
| `delete` | Delete files | `s3:DeleteObject` |

**Bucket and key.** The first argument is always the bucket, the second the key: the name of the
file in the bucket. A key is any text up to 1024 bytes, with slashes if you like. It cannot be
empty and cannot have `.` or `..` between slashes; that is an `ArgumentError`. A key is part of
every link to the file, so do not put anything into it that others must not read, such as the
name of a customer.

**Errors.** Wrong arguments raise an `ArgumentError` before anything is sent. If the server refuses
something, that is a `Noglobe::Error` with a `code`. Every method can raise those in
[Errors and retries](Errors-and-retries.md); below are only the special ones.

## Upload

```text
upload(bucket, key, data, content_type: nil, metadata: {}, expires_in: nil, overwrite: true, size: nil)
upload_file(bucket, key, path, **the same options)
```

From memory:

```ruby
pdf = File.binread("customer-1842.pdf")
result = storage.upload("statements", "2026/12/customer-1842.pdf", pdf, expires_in: 90 * DAY)
puts result.etag, result.expires_at
```

From a file. Large files are not loaded into memory:

```ruby
storage.upload_file("statements", "2026/12/customer-1842.pdf", "customer-1842.pdf", expires_in: 90 * DAY)
```

From a stream: anything with a `read` method like that of `IO`. A `File`, a `Tempfile` and a
`StringIO` know their length:

```ruby
File.open("customer-1842.pdf", "rb") do |file|
  storage.upload("statements", "2026/12/customer-1842.pdf", file)
end
```

It is read from where it stands to its end. A pipe does not know its length, so say it with
`size:` in bytes. If the length is wrong, that is an `ArgumentError` and nothing is stored:

```ruby
IO.popen(["cat", "customer-1842.pdf"], "rb") do |pipe|
  storage.upload("statements", "2026/12/from-a-pipe.pdf", pipe, size: File.size("customer-1842.pdf"))
end
```

Both methods return an `UploadResult`:

| Field | |
|---|---|
| `etag` | A text that changes with the content, in quotes, as the server sends it |
| `version_id` | The version, if the bucket keeps [versions](https://noglobe.io/docs/buckets-and-objects.html#versioning), otherwise `nil` |
| `expires_at` | When the file ends, a `Time` in UTC, or `nil` |

One upload is at most 5 GiB. For larger files use an S3 SDK, which sends them in parts, with the
same address, region and key and with path-style addresses.

### How long a file is kept

`expires_in` is a number of seconds from 60 up to 3650 days. After it nobody can read the file, and
the server deletes it. In Rails, `90.days` works too. Without `expires_in` the file stays until
somebody deletes it.

An upload to the same key replaces the file and its end. That is also how to change the end:
upload the file again.

### Content type

Browsers use the content type to decide what to do with a file. Without `content_type:` the
ending of the key decides:

| Ending | Content type |
|---|---|
| `pdf` | `application/pdf` |
| `txt`, `csv`, `html` | `text/plain`, `text/csv`, `text/html`, each with `; charset=utf-8` |
| `json`, `xml`, `zip` | `application/json`, `application/xml`, `application/zip` |
| `png`, `jpg`, `jpeg`, `gif`, `webp`, `svg` | `image/png`, `image/jpeg`, `image/jpeg`, `image/gif`, `image/webp`, `image/svg+xml` |
| `mp4`, `mp3` | `video/mp4`, `audio/mpeg` |
| `docx`, `xlsx` | those of Word and Excel |
| others | `application/octet-stream` |

```ruby
storage.upload("statements", "2026/12/notes", "# December", content_type: "text/markdown; charset=utf-8")
```

### Metadata

Short notes of your own that are stored with the file:

```ruby
storage.upload("statements", "2026/12/customer-1842.pdf", pdf,
               expires_in: 90 * DAY, metadata: { "statement-id" => 77_120, "made-by" => "billing" })
puts storage.get_info("statements", "2026/12/customer-1842.pdf").metadata["statement-id"]
```

Names have letters, digits and `-`, and come back in lower case. Values are plain ASCII text and
come back as strings. Everything else is an `ArgumentError`. More than 2 KiB together is refused
by the server with the code `MetadataTooLarge`.

Whoever has a link to the file can read its metadata too: it is in the headers of the answer.

### Not overwriting

Usually an upload replaces a file with the same key. With `overwrite: false` it fails instead, also
if two programs try it at the same moment:

```ruby
begin
  storage.upload("statements", "2026/12/customer-1842.pdf", pdf, overwrite: false)
rescue Noglobe::Error => e
  raise unless e.code == "PreconditionFailed"

  puts "There is one already"
end
```

Such an upload is not repeated by itself when the connection breaks, because the first attempt
may have been successful.

## Download

```text
download(bucket, key)                      returns the content
download(bucket, key) { |piece| ... }      gives the content to the block in pieces, returns nil
download_file(bucket, key, path)           writes it into a file, returns nil
```

Small files into memory. The string is binary; for text say which encoding it has:

```ruby
content = storage.download("statements", "2026/12/customer-1842.pdf")
puts content.bytesize

text = storage.download("statements", "2026/12/notes").force_encoding("UTF-8")
puts text
```

Large files in pieces, without holding all of it in memory:

```ruby
require "digest"

digest = Digest::SHA256.new
storage.download("statements", "2026/12/customer-1842.pdf") { |piece| digest << piece }
puts digest.hexdigest
```

If the connection breaks in the middle, you get an error such as `EOFError`. The block has seen a
part of the content then, so do not use that part.

Into a file:

```ruby
storage.download_file("statements", "2026/12/customer-1842.pdf", "copy.pdf")
```

`copy.pdf` appears only when it is complete. Until then the content is in a file next to it that
ends in `.part` and is removed if something fails. An existing `copy.pdf` is replaced.

If there is no such file, the code is `NoSuchKey`. If the key may not list the bucket, it is
`AccessDenied` instead, so that nobody can find out names by guessing.

## Look at a file

```text
get_info(bucket, key)                      returns an ObjectInfo
exists?(bucket, key)                       returns true or false; exist? is the same
```

```ruby
info = storage.get_info("statements", "2026/12/customer-1842.pdf")
puts "#{info.size} bytes, #{info.content_type}, changed #{info.last_modified}, ends #{info.expires_at}"

puts "it is there" if storage.exists?("statements", "2026/12/customer-1842.pdf")
puts "it is not" unless storage.exists?("statements", "2026/12/customer-9.pdf")
```

`ObjectInfo` has `size`, `content_type`, `etag`, `last_modified`, `version_id`, `expires_at` and
`metadata`. `version_id` and `expires_at` may be `nil`, times are in UTC.

For a file that is not there, `get_info` raises an error with `status` 404 and the code
`NotFound`. **`exists?` answers `false` only if the key may list the bucket.** With a key that may
only store and read, the server does not say whether a file is missing, and both raise
`AccessDenied`. Switch on **List all files** for the key if you use them.

## List

```text
list(bucket, prefix = "")                  returns an Enumerator
list(bucket, prefix = "") { |file| ... }
```

Every file whose key begins with the prefix. Each has `key`, `size`, `etag` and `last_modified`:

```ruby
storage.list("statements", "2026/12/").each { |file| puts "#{file.key} #{file.size}" }

total = storage.list("statements").sum(&:size)
puts "#{total} bytes in all"

newest = storage.list("statements", "2026/").max_by(&:last_modified)
puts newest.key
```

The server sends up to 1000 files at a time. The library asks for the next ones only when they are
needed, so `storage.list("statements").first(10)` is one request, also in a bucket with millions of
files.

## Delete

```text
delete(bucket, key)                        returns nil
```

```ruby
storage.delete("statements", "2026/12/notes")
storage.delete("statements", "2026/12/notes") # is no error
```

It also succeeds if there is no such file. Links to the file stop working. Everything under a
prefix:

```ruby
storage.list("statements", "2026/12/").each { |file| storage.delete("statements", file.key) }
```

For many files, [`delete_objects`](Administration.md#all-calls) of `Noglobe::Admin` is faster. For
files that have a known end, `expires_in` is simpler: there is nothing to clean up.
