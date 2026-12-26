# Getting started

At the end of this page a program of yours stores a PDF and prints a link to it. You need a
running server. [The quick start](https://noglobe.io/docs/quick-start.html) sets one up on your
computer; its address is then `http://localhost:9000`.

## 1. Install the library

In a project with a `Gemfile`:

```sh
bundle add noglobe
```

Without one:

```sh
gem install noglobe
```

It needs Ruby 2.6 or newer and nothing else.

## 2. Make a bucket and a key

Files are in buckets. An access key says who a program is and what it may do.

1. Open the console in a browser and sign in.
2. Under **Buckets** create the bucket `statements`. It is private: nobody can read its files
   without a key or a link.
3. Open the bucket and choose **Connect an application**.
4. Give the application a name. Leave **Store files** and **Read files and create links to them**
   switched on, that is enough for this page. Choose **Create key**.
5. The console shows the address of the server, the access key and the secret key. It shows the
   secret key only this once, so store it now.

This key works for this one bucket. Give each application a key of its own: then you can disable
one without stopping the others.

The program reads the key from the environment, so it is not in the source code:

```sh
export NOGLOBE_ACCESS_KEY=...
export NOGLOBE_SECRET_KEY=...
```

## 3. The first program

Put any PDF next to the program and call it `customer-1842.pdf`. Write this into `first.rb`, with
the address of your server as `endpoint`:

```ruby
require "noglobe"

DAY = 86_400 # seconds

storage = Noglobe::Client.new(
  endpoint: "https://files.example.com",
  access_key: ENV.fetch("NOGLOBE_ACCESS_KEY"),
  secret_key: ENV.fetch("NOGLOBE_SECRET_KEY")
)

result = storage.upload_file("statements", "2026/12/customer-1842.pdf", "customer-1842.pdf",
                             expires_in: 90 * DAY)
puts "Kept until #{result.expires_at}"

link = storage.create_link("statements", "2026/12/customer-1842.pdf", expires_in: 30 * DAY)
puts link
```

What happens:

- **`Noglobe::Client.new`** only remembers the address and the key. It does not talk to the
  server yet. It checks that the address looks right and that the key is not empty.
- **`upload_file`** sends the file. The first argument is the bucket, the second the name in the
  bucket, called the *key* of the file, the third the path on your computer. A key may contain
  slashes, so it looks like folders. After `expires_in` seconds the server deletes the file.
- **`create_link`** computes an address that opens this file for 30 days. The server is not asked
  for it.

Run it with `ruby first.rb`, or `bundle exec ruby first.rb` with a `Gemfile`. It prints something
like this; the link is one long line, shortened here:

```text
Kept until 2027-03-26 18:07:06 UTC
https://files.example.com/statements/2026/12/customer-1842.pdf?X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Credential=...
```

Open the link in a browser. It shows the PDF, without an account and without a password.

## If it does not work

| You see | Look at |
|---|---|
| `KeyError: key not found: "NOGLOBE_ACCESS_KEY"` | The variable is not set in this terminal |
| `ArgumentError: endpoint must be like https://files.example.com` | The address needs `http://` or `https://`, and nothing after the host and port |
| `Errno::ECONNREFUSED` | No server answers there. Is it running, is the port right? |
| `SocketError` | The name in the address is not known |
| `OpenSSL::SSL::SSLError` with `certificate verify failed` | The server has a certificate of your own authority: see [Configuration](Configuration.md#certificates-of-your-own-authority) |
| `Noglobe::Error` with the code `NoSuchBucket` | The bucket does not exist on this server |
| code `InvalidAccessKeyId` | The access key is not from this server, or was deleted |
| code `SignatureDoesNotMatch` | The secret key is wrong, perhaps cut off when it was copied |
| code `AccessDenied` | The key is for another bucket, lacks a right, or is disabled |
| code `RequestTimeTooSkewed` | The clock of your computer is wrong |

`e.code` of a `Noglobe::Error` has the code. More are in
[Errors and retries](Errors-and-retries.md).

## Next

- [Send a file to a customer](Send-a-file-to-a-customer.md): the same in a real application
- [Files](Files.md) and [Links](Links.md): everything these two can do
