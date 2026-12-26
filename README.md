# noglobe client for Ruby

[noglobe](https://noglobe.io) is open-source object storage for your own servers, with an
S3-compatible API and a web console. This library is for its management API: buckets,
users, access keys, policies, replication, the cluster. It covers everything the console
can do.

## Install

Ruby 2.6 or newer. No dependencies. The library is not on RubyGems yet; add it to your
`Gemfile`:

```ruby
gem "noglobe", git: "https://github.com/noglobeio/noglobe-ruby"
```

## Example

```ruby
require "aws-sdk-s3"
require "noglobe"

c = Noglobe::Client.new("https://storage.example.com")
c.login("admin", ENV.fetch("PASSWORD"), totp_secret: ENV.fetch("TOTP_SECRET"))

c.create_bucket(name: "photos")
c.create_user(name: "website", policies: ["ReadOnly"])
key = c.create_key("website", description: "web server")
s3 = Aws::S3::Client.new(**c.s3_options(key))

c.logout
```

Applications that store objects should use the AWS SDK; `s3_options` returns the settings
for it.

## Good to know

- Every call of the [console API](https://github.com/noglobeio/noglobe/blob/main/docs/wiki/Console-API.md)
  has a method: names in the path come first, everything else by keyword. Answers are
  hashes with strings as keys.
- Failures raise a `Noglobe::Error` with `status` and a stable `code` such as
  `AccessDenied`.
- `put_object` takes a string, a `File` or a `StringIO`. Files are sent without loading them
  into memory.
- `get_object` returns the content. For large objects give it a block, which gets the
  content piece by piece:

  ```ruby
  File.open("film.mp4", "wb") { |f| c.get_object("photos", key: "film.mp4") { |s| f.write(s) } }
  ```

The calls are generated: `node clients/generate.mjs` in the noglobe repository. Tests
against a fresh server:
`NOGLOBE_TEST_ADDRESS=... NOGLOBE_TEST_PASSWORD=... ruby test/test.rb`

## More

- [Using noglobe from applications](https://noglobe.io/docs/clients.html)
- [The management API](https://noglobe.io/docs/console-api.html) and
  [all of its calls](https://noglobe.io/docs/api-reference.html)
- [Start a server](https://noglobe.io/docs/quick-start.html) to try it

The version of the library follows its own count; it works with noglobe 0.4. The API may
still change until noglobe 1.0.

## Licence

[Apache-2.0](LICENSE). The code is written in the
[noglobe repository](https://github.com/noglobeio/noglobe/tree/main/clients); please open
issues and pull requests there.
