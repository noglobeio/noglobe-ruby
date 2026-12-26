# Configuration

## Options

```ruby
require "noglobe"

storage = Noglobe::Client.new(
  endpoint: "https://files.example.com",
  access_key: ENV.fetch("NOGLOBE_ACCESS_KEY"),
  secret_key: ENV.fetch("NOGLOBE_SECRET_KEY"),
  region: "us-east-1"
)
```

| Option | `Client` | `Admin` | |
|---|---|---|---|
| `endpoint:` | yes | yes | Address of the server: `http://` or `https://`, the host, and the port unless it is the usual one. Nothing after it. For `Admin` the address of the console; on most servers it is the same |
| `access_key:` | yes | yes | The access key |
| `secret_key:` | yes | yes | Its secret. Keep it on the server, never in a web page or in the source code |
| `region:` | yes | yes | `"us-east-1"` unless the server is configured differently |
| `public_endpoint:` | yes | no | The address in links, if people reach the server under [another one](Links.md#another-address-for-people) |
| `ca_file:` | yes | yes | A PEM file with certificates to trust, see below |

The first three are needed. All of them are checked at once: a wrong address or an empty key is an
`ArgumentError`. The server is not asked before the first call.

The library reads no variables or files for these options by itself. What it shows when it is printed
has no key:

```ruby
p storage
```

```text
#<Noglobe::Client https://files.example.com>
```

## Certificates of your own authority

With `https://` the library checks the certificate of the server against the authorities that Ruby
trusts. That cannot be switched off. If the certificate comes from an authority of your own, for
example in a company network, give the certificate of this authority:

```ruby
storage = Noglobe::Client.new(
  endpoint: "https://files.example.com",
  access_key: ENV.fetch("NOGLOBE_ACCESS_KEY"),
  secret_key: ENV.fetch("NOGLOBE_SECRET_KEY"),
  ca_file: "ca.pem"
)
```

It is trusted besides the others, and only by this object. A file that is missing or has no certificate
is an `ArgumentError`.

## Proxies

The library uses the proxy in the variables `http_proxy` and `https_proxy`, like other programs that
use Ruby's `net/http`. `no_proxy` has the hosts that are reached without it. There is no option for
it. This was tested with a proxy without a password.

## Threads and processes

One object can be used by many threads at the same time. Make one when the program starts and use it
everywhere; it keeps up to 8 connections open for the next requests, and there is nothing to close.
In Rails, an initializer is the right place, see
[Send a file to a customer](Send-a-file-to-a-customer.md#set-it-up).

```ruby
work = Queue.new
(1..20).each { |number| work << number }
4.times { work << nil }

threads = Array.new(4) do
  Thread.new do
    while (number = work.pop)
      storage.upload("statements", "2026/12/customer-#{number}.txt", "Statement #{number}")
    end
  end
end
threads.each(&:join)
```

It may also be made before the process is copied with `fork`, as web servers with several workers do:
each process opens its own connections. The library has not been tested in a `Ractor`.

## Testing your application

**Without a server.** Give the storage to your code as an argument, and give it something simpler
in tests. `create_link` needs no server, so a real `Noglobe::Client` with an invented key is also
fine for code that only makes links.

```ruby
require "minitest/autorun"

class StatementSender
  def initialize(storage)
    @storage = storage
  end

  def send_statement(number, pdf)
    key = "2026/12/customer-#{number}.pdf"
    @storage.upload("statements", key, pdf, expires_in: 90 * 86_400)
    @storage.create_link("statements", key, expires_in: 30 * 86_400)
  end
end

# Keeps files in memory and takes the same arguments as the real one.
class FakeStorage
  attr_reader :files

  def initialize
    @files = {}
  end

  def upload(bucket, key, data, **_options)
    @files["#{bucket}/#{key}"] = data
  end

  def create_link(bucket, key, expires_in:, download_as: nil)
    "https://files.example.com/#{bucket}/#{key}"
  end
end

class StatementSenderTest < Minitest::Test
  def test_stores_the_statement
    storage = FakeStorage.new
    link = StatementSender.new(storage).send_statement(1842, "%PDF")

    assert_equal "%PDF", storage.files["statements/2026/12/customer-1842.pdf"]
    assert_includes link, "customer-1842.pdf"
  end
end
```

A fake accepts what the real server refuses. So also run a few tests **against a real server**: start
one on your computer or in your pipeline with
[the quick start](https://noglobe.io/docs/quick-start.html), and give the tests a bucket and a key of
their own.
