# Errors and retries

## The three kinds

| Error | Means | Was the server asked? |
|---|---|---|
| `ArgumentError` | A mistake in the program: an empty key, a time out of range, a wrong size | no; with a wrong `size:` of a stream perhaps, but nothing was stored |
| `Noglobe::Error` | The server answered and refused | yes |
| Errors of Ruby, such as `Errno::ECONNREFUSED`, `SocketError`, `Net::OpenTimeout`, `Net::ReadTimeout`, `EOFError`, `OpenSSL::SSL::SSLError` | There was no complete answer | perhaps: it may have done what it was asked |

`Noglobe::Error` has

- `status`: the HTTP status, such as 404,
- `code`: a short name that does not change, such as `NoSuchKey`. Use it in programs,
- `message`: a sentence for people,
- `request_id`: finds the request in the log of the server. Write it into your own log.

```ruby
require "noglobe"

storage = Noglobe::Client.new(
  endpoint: "https://files.example.com",
  access_key: ENV.fetch("NOGLOBE_ACCESS_KEY"),
  secret_key: ENV.fetch("NOGLOBE_SECRET_KEY")
)

begin
  storage.download_file("statements", "2026/12/customer-9.pdf", "statement.pdf")
rescue Noglobe::Error => e
  if e.code == "NoSuchKey"
    puts "There is no such statement"
  else
    warn "#{e.code} (#{e.status}): #{e.message}, request #{e.request_id}"
  end
rescue SystemCallError, SocketError, IOError, Timeout::Error, OpenSSL::SSL::SSLError => e
  warn "The storage cannot be reached: #{e.message}"
end
```

With a key that may not list the bucket, the code for a missing file is `AccessDenied` instead of
`NoSuchKey`, so that nobody can find out names by guessing.

`SystemCallError` includes all `Errno::...`, `IOError` includes `EOFError`, and `Timeout::Error` includes
`Net::OpenTimeout` and `Net::ReadTimeout`. `SystemCallError` also stands for problems with your own
file, such as `Errno::ENOENT` or `Errno::ENOSPC`.

## Usual codes

| Status, code | Cause | What to do |
|---|---|---|
| 400 `AuthorizationHeaderMalformed` | The region is another one than that of the server | Set `region:`; the message says which one |
| 400 `KeyTooLongError` | The key has more than 1024 bytes | Use a shorter one |
| 400 `MetadataTooLarge` | More than 2 KiB of metadata | Store it in your database |
| 400 `MalformedPolicy` | A policy has a mistake | The message says where; `validate_policy` checks one without saving it |
| 403 `AccessDenied` | The key does not have this right, is disabled, or is for another bucket; or the file is missing and the key may not list the bucket | Look at the policy of the key in the console |
| 403 `InvalidAccessKeyId` | There is no such access key on this server | Wrong server, or the key was deleted |
| 403 `SignatureDoesNotMatch` | The secret key is wrong, or a proxy changes the address or the `Host` header | Copy the secret key again; look at the proxy |
| 403 `RequestTimeTooSkewed` | The clocks of the two computers differ too much | Set the clock, for example with NTP |
| 404 `NoSuchKey` | There is no such file; perhaps its time is over | |
| 404 `NoSuchBucket` | There is no such bucket | |
| 404 `NoSuchEntity` | There is no such user, group, policy or key | |
| 404 `NotFound` | The same for `get_info`: the answer to this request has no text that says more | |
| 409 `BucketAlreadyOwnedByYou` | `create_bucket`: it is there already | Often no problem |
| 409 `BucketNotEmpty` | `delete_bucket`: it still has files | Delete them first |
| 409 `EntityAlreadyExists` | The name of a user is taken | |
| 412 `PreconditionFailed` | An upload with `overwrite: false`, and the file exists | Decide what your program wants then |
| 503 `SlowDown`, `ServiceUnavailable` | The server is busy | Is repeated by itself; if it still fails, try again later |
| 3xx | The server, or a proxy, sent a redirect. The library never follows one | Use the address it points to as `endpoint` |

If an answer does not come from noglobe, for example from a proxy, the code is `Unknown`, or
`AccessDenied`, `NotFound` or `PreconditionFailed` after its status.

## What is repeated

When no connection was made, when it broke, or after the status 500, 502, 503 and 504, the library
tries again: at most 3 attempts, after about 0.2 and 0.6 seconds. After the last one you get the
error.

| Repeated | Not repeated |
|---|---|
| `upload` of a string, a file or a `StringIO`, and `upload_file` | `upload` with `overwrite: false` |
| `download`, `get_info`, `exists?`, `delete`, each page of `list` | `upload` of a pipe: it can be read only once |
| | `download` with a block, and `download_file`, once a part of the content has arrived |
| calls of `Noglobe::Admin` that only read (`GET`) | all other calls of `Noglobe::Admin` |

What is not repeated may have been done although you got an error of the connection. Look before you
try again: for example with `get_info` after an upload with `overwrite: false`.

These short repetitions help with a broken connection, not with a server that restarts. For work that
must be done, use the queue of your application, as in
[Send a file to a customer](Send-a-file-to-a-customer.md#errors).

## Time limits

- 10 seconds to make a connection.
- 60 seconds in which nothing at all arrives, or nothing can be sent.

There is no limit for a whole transfer: a large file may take as long as it needs. The limits cannot
be changed. With three attempts it can take a few minutes until a call fails, so do not
upload while somebody waits for a web page if you can do it in a job.
