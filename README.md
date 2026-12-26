# noglobe for Ruby

[noglobe](https://noglobe.io) is open-source object storage for your own servers, with an
S3-compatible API and a web console. With this library an application stores files, gives
people links to them that end by themselves, and administers the storage.

Ruby 2.6 or newer. No dependencies.

```sh
bundle add noglobe     # or: gem install noglobe
```

## Send a file to a customer

Store a statement for 90 days and mail a link that works for 30:

```ruby
require "noglobe"

DAY = 86_400 # seconds

storage = Noglobe::Client.new(
  endpoint: "https://files.example.com",
  access_key: ENV.fetch("NOGLOBE_ACCESS_KEY"),
  secret_key: ENV.fetch("NOGLOBE_SECRET_KEY")
)

storage.upload("statements", "2026/12/customer-1842.pdf", pdf, expires_in: 90 * DAY)

link = storage.create_link("statements", "2026/12/customer-1842.pdf", expires_in: 30 * DAY,
                           download_as: "Statement December 2026.pdf")
# Put the link into the mail. It opens without an account or a password.
```

Files are private: only this link opens this one file, as often as the customer likes. After
30 days the link ends, after 90 days the server deletes the file. Whoever has the link can open
it, so send it only to the customer; to end it earlier, delete the file or disable the key.

Create the key in the console under **Access keys**, with a policy that allows only what the
application does:

```json
{ "Version": "2012-10-17",
  "Statement": [{ "Effect": "Allow", "Action": ["s3:PutObject", "s3:GetObject"], "Resource": "arn:aws:s3:::statements/*" }] }
```

## Files

```ruby
storage.upload_file("photos", "cat.jpg", "/tmp/cat.jpg")
storage.download_file("photos", "cat.jpg", "/tmp/copy.jpg")

text = storage.download("notes", "todo.txt").force_encoding("UTF-8")
info = storage.get_info("notes", "todo.txt") # info.size, info.expires_at
storage.delete("notes", "old.txt") if storage.exists?("notes", "old.txt")

storage.list("photos", "2026/").each { |file| puts "#{file.key} #{file.size}" }

# A large file in pieces, without holding all of it in memory:
storage.download("films", "film.mp4") { |piece| response.write(piece) }

# A browser can send a file directly: fetch(address, { method: "PUT", body: file })
address = storage.create_upload_link("photos", "from-browser.jpg", expires_in: 600)
```

`upload` takes a string or an `IO`: a `File`, a `StringIO`, an uploaded file of Rails, or a
pipe with its `size:` in bytes. Options: `content_type:`, `metadata:`, `expires_in:`,
`overwrite: false`. One upload is at most 5 GiB; for larger files use an S3 SDK with the same
address and key.

`expires_in:` is in seconds; in Rails `90.days` works too. `list` returns an `Enumerator` and
asks the server for more only when it is needed.

## Administration

```ruby
admin = Noglobe::Admin.new(endpoint: "https://console.example.com", access_key: access_key, secret_key: secret_key)

admin.create_bucket(name: "statements")
admin.create_user(name: "billing", policies: ["ReadOnly"])
key = admin.create_access_key("billing", description: "billing job")
key["secret_key"] # shown only this once
```

Names in the path come first, everything else by keyword. Answers are hashes with strings as
keys. For users, keys, policies and the cluster the access key needs a policy of its own that
allows the `iam:` or `admin:` actions.

## Good to know

- There is nothing to open or close: each request is signed with the access key. Keep the
  secret key on the server, never in a web page.
- One `Client` or `Admin` can serve all threads.
- Failures raise a `Noglobe::Error` with `status`, a stable `code` such as `NoSuchKey` or
  `AccessDenied`, and a `request_id` to find it in the server's log. Wrong arguments are an
  `ArgumentError`. Without a connection you get the usual errors of Ruby, such as
  `Errno::ECONNREFUSED`.
- Broken connections and overloaded servers are tried again, up to three times.
- If people reach the storage under another address than the application, give it as
  `public_endpoint:`: it is used in links.
- A certificate of your own authority: give its PEM file as `ca_file: "ca.pem"`. It is trusted
  besides those of the system.

## More

- [Using noglobe from applications](https://noglobe.io/docs/clients.html)
- [All calls of the management API](https://noglobe.io/docs/api-reference.html)
- [Start a server](https://noglobe.io/docs/quick-start.html) to try it

Version 0.5 of the library needs noglobe 0.5. The API may still change until noglobe 1.0.

## Licence

[Apache-2.0](https://github.com/noglobeio/noglobe-ruby/blob/main/LICENSE). The code is written in the
[noglobe repository](https://github.com/noglobeio/noglobe/tree/main/clients); please open
issues and pull requests there.
