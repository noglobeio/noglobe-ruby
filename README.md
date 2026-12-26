# noglobe for Ruby

[![Gem version](https://img.shields.io/gem/v/noglobe)](https://rubygems.org/gems/noglobe)
[![Licence: Apache-2.0](https://img.shields.io/badge/licence-Apache--2.0-blue)](https://github.com/noglobeio/noglobe-ruby/blob/main/LICENSE)

[noglobe](https://noglobe.io) is open-source object storage for your own servers, with an
S3-compatible API and a web console. With this library a Ruby program stores files, gives people
links to them that end by themselves, and administers the storage.

```sh
bundle add noglobe     # or: gem install noglobe
```

Ruby 2.6 or newer, no other gems. The server must be noglobe 0.5 or newer;
[start one](https://noglobe.io/docs/quick-start.html) on your computer to try it.

## Send a file to a customer

Store a statement for 90 days and print a link that works for 30:

```ruby
require "noglobe"

DAY = 86_400 # seconds

storage = Noglobe::Client.new(
  endpoint: "https://files.example.com",
  access_key: ENV.fetch("NOGLOBE_ACCESS_KEY"),
  secret_key: ENV.fetch("NOGLOBE_SECRET_KEY")
)

storage.upload_file("statements", "2026/12/customer-1842.pdf", "customer-1842.pdf", expires_in: 90 * DAY)

link = storage.create_link("statements", "2026/12/customer-1842.pdf",
                           expires_in: 30 * DAY, download_as: "Statement December 2026.pdf")
puts link # Put it into the mail. It opens without an account or a password.
```

Files are private: only this link opens this one file, as often as the customer likes. After 30 days
the link ends, after 90 days the server deletes the file. Whoever has the link can open it, so send
it only to the customer. To end it earlier, delete the file or disable the key.

[The whole case with Rails](https://github.com/noglobeio/noglobe-ruby/blob/main/docs/wiki/Send-a-file-to-a-customer.md):
a job, a mail, errors, and a link for customers who sign in.

## The access key

`statements` is a bucket, a named place for files. In the console open **Buckets**, create it, and
choose **Connect an application** on its page. That makes an access key for this bucket only, and shows
its two parts. Put them into the variables `NOGLOBE_ACCESS_KEY` and `NOGLOBE_SECRET_KEY`.

The key has a policy that allows only what you choose there. For the program above:

```json
{ "Version": "2012-10-17",
  "Statement": [{ "Effect": "Allow", "Action": ["s3:PutObject", "s3:GetObject"], "Resource": "arn:aws:s3:::statements/*" }] }
```

To list files the key also needs `s3:ListBucket` for `arn:aws:s3:::statements`, to delete them
`s3:DeleteObject`.

## Files

These lines continue the program above:

```ruby
storage.upload("statements", "2026/12/note.txt", "Sent on Friday", metadata: { "made-by" => "billing" })
text = storage.download("statements", "2026/12/note.txt").force_encoding("UTF-8")
puts text

storage.download_file("statements", "2026/12/customer-1842.pdf", "copy.pdf")

info = storage.get_info("statements", "2026/12/customer-1842.pdf")
puts "#{info.size} bytes, ends #{info.expires_at}"

storage.list("statements", "2026/12/").each { |file| puts "#{file.key} #{file.size}" }
storage.delete("statements", "2026/12/note.txt") if storage.exists?("statements", "2026/12/note.txt")
```

| Method | |
|---|---|
| `upload(bucket, key, data, **options)` | Stores a string or an `IO`. Options: `content_type:`, `metadata:`, `expires_in:`, `overwrite: false`, `size:` for a pipe. Returns `etag`, `version_id`, `expires_at` |
| `upload_file(bucket, key, path, **options)` | The same from a file, without loading it into memory |
| `download(bucket, key)` | The content as a binary string; with a block, the block gets it in pieces |
| `download_file(bucket, key, path)` | Into a file, which appears only when it is complete |
| `get_info(bucket, key)` | `size`, `content_type`, `etag`, `last_modified`, `version_id`, `expires_at`, `metadata` |
| `exists?(bucket, key)` | `true` or `false` |
| `delete(bucket, key)` | Also succeeds if there is no such file |
| `list(bucket, prefix = "")` | An `Enumerator` of files with `key`, `size`, `etag`, `last_modified` |
| `create_link(bucket, key, expires_in:, download_as: nil)` | A link to a file, for up to 366 days |
| `create_upload_link(bucket, key, expires_in:)` | A link to store a file, for up to 7 days |

`expires_in:` is in seconds. In Rails `90.days` works too. One upload is at most 5 GiB; for larger
files use an S3 SDK with the same address and key. More in
[Files](https://github.com/noglobeio/noglobe-ruby/blob/main/docs/wiki/Files.md).

## Links

Besides links to read there are links to upload, so that a browser can send a file directly to the
storage:

```ruby
address = storage.create_upload_link("statements", "inbox/photo.jpg", expires_in: 600)
puts address # in the browser: fetch(address, { method: "PUT", body: file })
```

The bucket must allow the address of your web page for this. That, and how to end links early, is in
[Links](https://github.com/noglobeio/noglobe-ruby/blob/main/docs/wiki/Links.md).

## Administration

`Noglobe::Admin` manages buckets, users, access keys and policies. It needs another access key, whose
own policy names actions such as `iam:CreateUser`:

```ruby
require "noglobe"

admin = Noglobe::Admin.new(
  endpoint: "https://files.example.com",
  access_key: ENV.fetch("NOGLOBE_ACCESS_KEY"),
  secret_key: ENV.fetch("NOGLOBE_SECRET_KEY")
)

admin.create_bucket(name: "photos")
admin.create_user(name: "gallery", policies: ["ReadOnly"])
key = admin.create_access_key("gallery", description: "web site")
puts key["access_key_id"] # and key["secret_key"], which is shown only this once
```

Names that say what a call is about come first, everything else by keyword. Answers are hashes with
strings as keys. The policy and all calls are in
[Administration](https://github.com/noglobeio/noglobe-ruby/blob/main/docs/wiki/Administration.md).

## Errors

- If the server refuses something, that is a `Noglobe::Error` with `status`, a `code` that does not
  change, such as `NoSuchKey` or `AccessDenied`, a `message`, and a `request_id` to find it in the log
  of the server.
- Wrong arguments are an `ArgumentError`. Without a connection you get the usual errors of Ruby, such as
  `Errno::ECONNREFUSED`.
- Broken connections and busy servers are tried again, up to three times, if that can do no harm.

The usual codes and what to do are in
[Errors and retries](https://github.com/noglobeio/noglobe-ruby/blob/main/docs/wiki/Errors-and-retries.md).

## Configuration

| Option | |
|---|---|
| `endpoint:`, `access_key:`, `secret_key:` | Needed |
| `region:` | `"us-east-1"` unless the server is configured differently |
| `public_endpoint:` | The address in links, if people reach the server under another one than the program. Only `Client` |
| `ca_file:` | A PEM file with the certificate of your own authority, trusted besides those of the system |

Make one object when the program starts; all threads can use it. There is nothing to open or close. Keep
the secret key on the server, never in a web page. Proxies, processes and how to test your application:
[Configuration](https://github.com/noglobeio/noglobe-ruby/blob/main/docs/wiki/Configuration.md).

## Versions

Tested with Ruby 2.6 and 3.4. Version 0.5 of the library needs noglobe 0.5. The API may still change
until noglobe 1.0. Version 0.4 was different: see
[Upgrading from 0.4](https://github.com/noglobeio/noglobe-ruby/blob/main/docs/wiki/Upgrading-from-0.4.md).

## Documentation

- [Home](https://github.com/noglobeio/noglobe-ruby/blob/main/docs/wiki/Home.md)
- [Getting started](https://github.com/noglobeio/noglobe-ruby/blob/main/docs/wiki/Getting-started.md)
- [Send a file to a customer](https://github.com/noglobeio/noglobe-ruby/blob/main/docs/wiki/Send-a-file-to-a-customer.md)
- [Files](https://github.com/noglobeio/noglobe-ruby/blob/main/docs/wiki/Files.md)
- [Links](https://github.com/noglobeio/noglobe-ruby/blob/main/docs/wiki/Links.md)
- [Administration](https://github.com/noglobeio/noglobe-ruby/blob/main/docs/wiki/Administration.md)
- [Errors and retries](https://github.com/noglobeio/noglobe-ruby/blob/main/docs/wiki/Errors-and-retries.md)
- [Configuration](https://github.com/noglobeio/noglobe-ruby/blob/main/docs/wiki/Configuration.md)
- [Upgrading from 0.4](https://github.com/noglobeio/noglobe-ruby/blob/main/docs/wiki/Upgrading-from-0.4.md)
- [The server's documentation](https://noglobe.io/docs/) and
  [all calls of the management API](https://noglobe.io/docs/api-reference.html)

## Contributing

The code is written in the [noglobe repository](https://github.com/noglobeio/noglobe), in the folder
`clients/ruby`. Please open issues and pull requests there.

## Licence

[Apache-2.0](https://github.com/noglobeio/noglobe-ruby/blob/main/LICENSE)
