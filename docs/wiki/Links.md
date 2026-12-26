# Links

A link lets somebody without an account read one file, or store one. An application makes links
with its access key, and may make as many as it likes: the library computes them, the server is
not asked. The key needs the right **Read files and create links to them** (`s3:GetObject`), for
links to upload **Store files** (`s3:PutObject`).

The examples on this page continue this program:

```ruby
require "noglobe"

DAY = 86_400 # seconds

storage = Noglobe::Client.new(
  endpoint: "https://files.example.com",
  access_key: ENV.fetch("NOGLOBE_ACCESS_KEY"),
  secret_key: ENV.fetch("NOGLOBE_SECRET_KEY")
)
storage.upload_file("statements", "2026/12/customer-1842.pdf", "customer-1842.pdf", expires_in: 90 * DAY)
```

## A link to a file

```text
create_link(bucket, key, expires_in:, download_as: nil)      returns the address as a String
```

```ruby
link = storage.create_link("statements", "2026/12/customer-1842.pdf", expires_in: 30 * DAY)
puts link
```

**How long it works.** `expires_in` is in seconds, from 1 second to 366 days. Anything else is an
`ArgumentError`. The link can be opened as often as somebody likes until then. It never works longer
than the file or the access key exists.

**What it shows.** Browsers show a PDF or an image, and save what they cannot show. With
`download_as:` they save the file, under this name:

```ruby
link = storage.create_link("statements", "2026/12/customer-1842.pdf",
                           expires_in: 30 * DAY, download_as: "Statement December 2026.pdf")
puts link
```

The name may have letters of any language.

**What is visible.** The bucket, the key of the file, the name in `download_as` and the access key,
but not the secret key, can be read in the link. So use the number of a customer or a random
text in them, not a name or an address.

**When it does not work.** Somebody who opens a link in a browser after its end sees a page that says
so. If the file is gone, the page says that there is nothing. The library does not check whether the
file exists when it makes the link.

A link is for reading with `GET`. Other requests, `HEAD` too, are refused.

## Ending a link early

One link of an application cannot be ended alone. These end it:

- Delete the file: `storage.delete("statements", "2026/12/customer-1842.pdf")`. All links to this
  file stop working. Uploading a file to the same key makes them work again, with the new content.
- Disable the access key in the console, or with
  [`set_access_key_status`](Administration.md#access-keys). All links made with this key stop
  working, so give each application its own key.

If you have to end single links, let the server make them. That is a call of
[`Noglobe::Admin`](Administration.md), which also works with a key that may read the file:

```ruby
admin = Noglobe::Admin.new(
  endpoint: "https://files.example.com",
  access_key: ENV.fetch("NOGLOBE_ACCESS_KEY"),
  secret_key: ENV.fetch("NOGLOBE_SECRET_KEY")
)

shared = admin.create_share_link("statements", key: "2026/12/customer-1842.pdf", seconds: 30 * DAY, download: true)
puts "https://files.example.com#{shared["address"]}"

admin.delete_share_link("statements", id: shared["id"])
```

## Another address for people

A link begins with the `endpoint`. If your application reaches the server under another address
than the people who get the links, say which one to use in links:

```ruby
inside = Noglobe::Client.new(
  endpoint: "http://10.0.0.5:9000",
  public_endpoint: "https://files.example.com",
  access_key: ENV.fetch("NOGLOBE_ACCESS_KEY"),
  secret_key: ENV.fetch("NOGLOBE_SECRET_KEY")
)
puts inside.create_link("statements", "2026/12/customer-1842.pdf", expires_in: 600)
```

The address is part of the signature. Replacing it in a finished link makes the link invalid. A
proxy in front of the server must pass on the `Host` header unchanged.

## A link to upload

```text
create_upload_link(bucket, key, expires_in:)                 returns the address as a String
```

Somebody with this link can store the file with this key, with one HTTP request `PUT` and the content
as its body. Your application does not have to pass the content on. The link works for 1 second to
7 days:

```ruby
require "net/http"

address = URI(storage.create_upload_link("statements", "inbox/photo.jpg", expires_in: 600))

answer = Net::HTTP.start(address.host, address.port, use_ssl: address.scheme == "https") do |http|
  http.send_request("PUT", address.request_uri, "the content", "Content-Type" => "image/jpeg")
end
puts answer.code
puts storage.get_info("statements", "inbox/photo.jpg").content_type
```

- The link can be used more than once until it ends. The last upload stays.
- It does not limit the type of the file or its size, apart from the 5 GiB of any upload. Look at the
  file with `get_info` before you use it.
- Choose the key yourself for each upload, for example with `SecureRandom.uuid`. Do not take the name
  that a user sends.
- The file has no end of its own. A rule of the bucket can delete what is left over, see below.

### From a browser

A script in a web page can send a file directly to the storage. Your application makes the link and
gives it to the page:

```js
async function send(address, file) {
  const answer = await fetch(address, { method: "PUT", body: file });
  if (!answer.ok) throw new Error(`The upload failed: ${answer.status}`);
}
```

`file` is what `<input type="file">` gives. The browser sends its content type along.

Browsers allow this only if the bucket permits the address of your web page. That is a CORS rule. Set
it once, in the console on the **Settings** tab of the bucket or with a program. The second rule
here deletes what is older than 7 days under `inbox/`:

```ruby
require "noglobe"

admin = Noglobe::Admin.new(
  endpoint: "https://files.example.com",
  access_key: ENV.fetch("NOGLOBE_ACCESS_KEY"),
  secret_key: ENV.fetch("NOGLOBE_SECRET_KEY")
)

admin.set_bucket_cors("statements", rules: [
  { origins: ["https://app.example.com"], methods: ["PUT"], headers: ["content-type"], max_age: 3600 }
])
admin.set_bucket_lifecycle("statements", rules: [
  { id: "inbox", enabled: true, prefix: "inbox/", expire_days: 7 }
])
```

Both calls replace all rules of this kind that the bucket has. The key needs `s3:PutBucketCors` and
`s3:PutLifecycleConfiguration`, so use another key than that of the application. A CORS rule gives
nobody access: without the link the upload is still refused.
