# noglobe for Ruby

[noglobe](https://noglobe.io) stores files on your own servers. It speaks the same protocol as
Amazon S3 and has a web console. With this library a Ruby program can

- **store and read files**, and say how long each of them is kept,
- **give people links** to single files. A link needs no account and ends by itself,
- **administer the storage**: buckets, users, access keys, rules.

A typical use: an application makes a statement as a PDF, stores it for 90 days and mails the
customer a link that works for 30.

## What it needs

- Ruby 2.6 or newer. The library has no dependencies.
- A noglobe server of version 0.5 or newer. [Start one](https://noglobe.io/docs/quick-start.html)
  on your computer to try it.
- An access key. That is a name and a secret for a program, made in the console. There is no login
  and nothing to open or close.

## The shortest useful program

```ruby
require "noglobe"

storage = Noglobe::Client.new(
  endpoint: "https://files.example.com",
  access_key: ENV.fetch("NOGLOBE_ACCESS_KEY"),
  secret_key: ENV.fetch("NOGLOBE_SECRET_KEY")
)

storage.upload("statements", "2026/12/hello.txt", "Hello!", expires_in: 3600)
puts storage.create_link("statements", "2026/12/hello.txt", expires_in: 600)
```

It stores a small file for an hour, in the bucket `statements`, and prints a link to it that
works for ten minutes. A bucket is a named place for files. How to get a bucket and a key is in
[Getting started](Getting-started.md).

## Pages

| Page | What it answers |
|---|---|
| [Getting started](Getting-started.md) | From nothing to the first link |
| [Send a file to a customer](Send-a-file-to-a-customer.md) | The whole case with Rails, or as a script |
| [Files](Files.md) | Upload, download, list and delete |
| [Links](Links.md) | Links to download and to upload, also from a browser |
| [Administration](Administration.md) | Buckets, users, keys and policies from a program |
| [Errors and retries](Errors-and-retries.md) | What can go wrong and what to do then |
| [Configuration](Configuration.md) | All options, certificates, proxies, threads, tests |
| [Upgrading from 0.4](Upgrading-from-0.4.md) | Old and new names |

The server has [its own documentation](https://noglobe.io/docs/).
