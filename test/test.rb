# frozen_string_literal: true

# node ../test-server.mjs -- ruby -w test/test.rb
# Without a server only what needs none is tested.
require "json"
require "net/http"
require "socket"
require "openssl"
require "stringio"
require "tmpdir"
require_relative "../lib/noglobe"

DAY = 86_400
MIB = 1 << 20

def equal(wanted, got)
  raise "wanted #{wanted.inspect}, got #{got.inspect}" unless wanted == got
end

def check(what)
  raise "not true" unless what
end

def fails(type, status = nil, code = nil)
  begin
    yield
  rescue type => e
    equal(status, e.status) if status
    equal(code, e.code) if code
    return e
  end
  raise "no #{type}"
end

# A server that gives these answers, one for each connection, and returns what
# it was asked.
def answers(*list)
  server = TCPServer.new("127.0.0.1", 0)
  asked = []
  thread = Thread.new do
    list.each do |answer|
      socket = server.accept
      head = +""
      head << socket.gets until head.end_with?("\r\n\r\n")
      asked << head + socket.read(head[/^content-length: (\d+)/i, 1].to_i)
      socket.write(answer)
      socket.close
    end
  end
  yield Noglobe::Client.new(endpoint: "http://127.0.0.1:#{server.addr[1]}", access_key: "a", secret_key: "b")
  asked
ensure
  thread.kill
  server.close
end

# ---- without a server
VECTOR = "https://files.example.com/statements/2026/m%C3%BC%C5%9Ft%C9%99ri%201.pdf?X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Credential=AKIAIOSFODNN7EXAMPLE%2F20260102%2Fus-east-1%2Fs3%2Faws4_request&X-Amz-Date=20260102T030405Z&X-Amz-Expires=2592000&X-Amz-SignedHeaders=host&response-content-disposition=attachment%3B%20filename%3D%22__xar__.pdf%22%3B%20filename%2A%3DUTF-8%27%27%25C3%2587%25C4%25B1xar%25C4%25B1%25C5%259F.pdf&X-Amz-Signature=2a96a70f4aaf81b8a3c3b0c5d7ccce5a92e4a89adb530f809b3f569c6b3af828"
keys = { access_key: "AKIAIOSFODNN7EXAMPLE", secret_key: "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY" }
example = Noglobe::Client.new(endpoint: "https://files.example.com", **keys)
vector = { expires_in: 30 * DAY, download_as: "Çıxarış.pdf", now: Time.utc(2026, 1, 2, 3, 4, 5) }
equal(VECTOR, example.create_link("statements", "2026/müştəri 1.pdf", **vector))
equal(VECTOR, example.create_link("statements", "2026/müştəri 1.pdf".b, **vector))
public_one = Noglobe::Client.new(endpoint: "http://10.0.0.1:9000", public_endpoint: "https://files.example.com/", **keys)
equal(VECTOR, public_one.create_link("statements", "2026/müştəri 1.pdf", **vector))
form = example.create_upload_form("uploads", key_prefix: "customer-42/", max_bytes: 1_048_576, expires_in: DAY, content_type: "image/png", now: Time.utc(2026, 1, 2, 3, 4, 5))
equal("https://files.example.com/uploads", form["url"])
equal("customer-42/${filename}", form["fields"]["key"])
equal("ea030c09f68528e65da521417c7b703e6a972bb0e9c274eccc199316632cb806", form["fields"]["x-amz-signature"])
[example, Noglobe::Admin.new(endpoint: "https://files.example.com", **keys)].each do |object|
  equal("#<#{object.class} https://files.example.com>", object.inspect)
  object.instance_variables.each { |name| check(!object.instance_variable_get(name).inspect.include?("EXAMPLEKEY")) }
end
["files.example.com", "ftp://x", "https://x/path", "https://u:p@x", "https://x?a", "https://", "a b", "", nil].each do |endpoint|
  fails(ArgumentError) { Noglobe::Client.new(endpoint: endpoint, access_key: "a", secret_key: "b") }
end
fails(ArgumentError) { Noglobe::Client.new(endpoint: "https://x", access_key: "a", secret_key: "") }
fails(ArgumentError) { Noglobe::Client.new(endpoint: "https://x", access_key: nil, secret_key: "b") }
[367 * DAY, 0, 1.5, "60", nil].each { |s| fails(ArgumentError) { example.create_link("b1b", "k", expires_in: s) } }
fails(ArgumentError) { example.create_upload_link("b1b", "k", expires_in: 8 * DAY) }
["a/../b", ".", "a/.", "", nil, "\xff"].each { |key| fails(ArgumentError) { example.get_info("b1b", key) } }
["", "A", "a/b", nil].each { |bucket| fails(ArgumentError) { example.list(bucket) } }
fails(ArgumentError) { example.upload("b1b", "k", "x", expires_in: 5) }
fails(ArgumentError) { example.upload("b1b", "k", "x", metadata: { "a_b" => "x" }) }
fails(ArgumentError) { example.upload("b1b", "k", "x", metadata: { a: "ü" }) }
fails(ArgumentError) { example.upload("b1b", "k", "x", metadata: { a: "x\n" }) }
fails(ArgumentError) { example.upload("b1b", "k", 5) }

busy = "HTTP/1.1 503 Busy\r\nContent-Length: 0\r\n\r\n"
ok = "HTTP/1.1 200 OK\r\nContent-Length: 5\r\n\r\nhello"
short = "HTTP/1.1 200 OK\r\nContent-Length: 50\r\n\r\nhello"
# Repeated: a busy server, no answer at all, half an answer.
equal(3, answers(busy, "", ok) { |c| equal("hello", c.download("b1b", "k")) }.size)
equal(2, answers(short, ok) { |c| equal("hello", c.download("b1b", "k")) }.size)
sent = answers(busy, ok) { |c| c.upload("b1b", "k", StringIO.new("content")) }
equal(%w[content content], sent.map { |s| s[/\r\n\r\n(.*)/m, 1] })
equal(3, answers(busy, busy, busy, ok) { |c| fails(Noglobe::Error, 503, "Unknown") { c.delete("b1b", "k") } }.size)
# Not repeated.
equal(1, answers(busy, ok) { |c| fails(Noglobe::Error, 503) { c.upload("b1b", "k", "x", overwrite: false) } }.size)
moved = "HTTP/1.1 307 Moved\r\nLocation: http://127.0.0.1:1/\r\nContent-Length: 0\r\n\r\n"
equal(1, answers(moved, ok) { |c| fails(Noglobe::Error, 307) { c.download("b1b", "k") } }.size)
Dir.mktmpdir do |dir|
  equal(1, answers(short, ok) { |c| fails(EOFError) { c.download_file("b1b", "k", "#{dir}/k") } }.size)
  equal([], Dir.children(dir))
end
packed = "HTTP/1.1 200 OK\r\nContent-Encoding: gzip\r\nContent-Length: 5\r\n\r\nhello"
answers(packed) { |c| equal("hello", c.download("b1b", "k")) }

moved_admin = "HTTP/1.1 302 Found\r\nLocation: /\r\nContent-Length: 0\r\n\r\n"
answers(moved_admin) { |c| fails(Noglobe::Error, 302) { c.exists?("b1b", "k") } }
# The content type comes from the last segment of the key.
types = { "pdf" => "application/octet-stream", "a.pdf/b" => "application/octet-stream", "a.b/C.PDF" => "application/pdf" }
types.each do |key, type|
  equal(type, answers(ok) { |c| c.upload("b1b", key, "") }[0][/^content-type: (.*)\r/i, 1])
end
# A wrong size is found before everything was sent.
[["xy", 3], ["xy", 1], ["x", 0]].each do |data, size|
  fails(ArgumentError) { example.upload("b1b", "k", data, size: size) }
end

# A certificate of a private authority is trusted only if it is given.
Dir.mktmpdir do |dir|
  pair = OpenSSL::PKey::RSA.new(2048)
  certificate = OpenSSL::X509::Certificate.new
  certificate.version = 2
  certificate.serial = 1
  certificate.subject = certificate.issuer = OpenSSL::X509::Name.parse("/CN=localhost")
  certificate.public_key = pair.public_key
  certificate.not_before = Time.now - 60
  certificate.not_after = Time.now + DAY
  extensions = OpenSSL::X509::ExtensionFactory.new(certificate, certificate)
  certificate.add_extension(extensions.create_extension("basicConstraints", "CA:TRUE", true))
  certificate.add_extension(extensions.create_extension("subjectAltName", "DNS:localhost"))
  certificate.sign(pair, OpenSSL::Digest.new("SHA256"))
  File.write("#{dir}/ca.pem", certificate.to_pem)
  File.write("#{dir}/none.pem", "")
  context = OpenSSL::SSL::SSLContext.new
  context.cert = certificate
  context.key = pair
  tcp = TCPServer.new("127.0.0.1", 0)
  secure = OpenSSL::SSL::SSLServer.new(tcp, context)
  thread = Thread.new do
    loop do
      socket = secure.accept
      nil until socket.gets == "\r\n"
      socket.write(ok)
      socket.close
    rescue OpenSSL::SSL::SSLError, SystemCallError
      next
    end
  end
  own = { endpoint: "https://localhost:#{tcp.addr[1]}", access_key: "a", secret_key: "b" }
  fails(OpenSSL::SSL::SSLError) { Noglobe::Client.new(**own).download("b1b", "k") }
  equal("hello", Noglobe::Client.new(**own, ca_file: "#{dir}/ca.pem").download("b1b", "k"))
  %w[none.pem missing.pem].each { |f| fails(ArgumentError) { Noglobe::Admin.new(**own, ca_file: "#{dir}/#{f}") } }
  thread.kill
  tcp.close
end

endpoint = ENV["NOGLOBE_ENDPOINT"]
unless endpoint
  puts "ok, without a server"
  exit
end

options = { endpoint: endpoint, access_key: ENV.fetch("NOGLOBE_ACCESS_KEY"), secret_key: ENV.fetch("NOGLOBE_SECRET_KEY") }
admin = Noglobe::Admin.new(**options)
client = Noglobe::Client.new(**options)
bucket = "ruby-test"
get = ->(link) { Net::HTTP.get_response(URI(link)) }

# ---- files
admin.create_bucket(name: bucket)
odd = "a b/ü+?&%'()*!~.txt"
up = client.upload(bucket, odd, "hello", metadata: { Owner: "a  b" })
check(up.etag && up.expires_at.nil? && up.frozen?)
equal("hello", client.download(bucket, odd))
info = client.get_info(bucket, odd)
equal([5, "text/plain; charset=utf-8", up.etag], [info.size, info.content_type, info.etag])
equal({ "owner" => "a  b" }, info.metadata)
check((info.last_modified - Time.now).abs < 60)
fails(Noglobe::Error, 412, "PreconditionFailed") { client.upload(bucket, odd, "again", overwrite: false) }
client.upload(bucket, "empty", "")
equal(0, client.get_info(bucket, "empty").size)
equal("", client.download(bucket, "empty"))
client.upload(bucket, "own-type", "x", content_type: "text/x-own;  a=b", metadata: { a: 1, b: "" })
equal("1", client.get_info(bucket, "own-type").metadata["a"])

large = Random.new(7).bytes(3 * MIB)
pipe = lambda do |content, size|
  from, to = IO.pipe
  writer = Thread.new do
    to.binmode.write(content)
  rescue Errno::EPIPE
    nil # nobody reads the rest
  ensure
    to.close
  end
  begin
    client.upload(bucket, "stream", from, size: size)
  ensure
    from.close
    writer.join
  end
end
pipe.call(large, large.bytesize)
pieces = []
equal(nil, client.download(bucket, "stream") { |piece| pieces << piece })
check(pieces.size > 1 && pieces.join == large)
equal("first", client.download(bucket, "stream") { |_| break "first" })
client.delete(bucket, "stream")
IO.pipe { |from, _| fails(ArgumentError) { client.upload(bucket, "stream", from) } }
[["xy", 3], ["xy", 1], [large, MIB], ["x", 0]].each { |data, size| fails(ArgumentError) { pipe.call(data, size) } }
equal(false, client.exists?(bucket, "stream"))
equal([true, true], [client.exists?(bucket, odd), client.exist?(bucket, odd)])
rest = StringIO.new("not this, but this")
rest.seek(10)
client.upload(bucket, "rest", rest)
equal("but this", client.download(bucket, "rest"))
e = fails(Noglobe::Error, 404, "NoSuchKey") { client.download(bucket, "none") }
check(!e.request_id.empty? && !e.message.empty?)

Dir.mktmpdir do |dir|
  File.binwrite("#{dir}/in.pdf", large)
  client.upload_file(bucket, "in.pdf", "#{dir}/in.pdf")
  client.download_file(bucket, "in.pdf", "#{dir}/out.pdf")
  check(File.binread("#{dir}/out.pdf") == large)
  fails(Noglobe::Error, 404) { client.download_file(bucket, "none", "#{dir}/none") }
  equal(%w[in.pdf out.pdf], Dir.children(dir).sort)
end

# ---- a file that ends, and links to it
statement = client.upload(bucket, "statement.pdf", "%PDF-1.7", expires_in: 90 * DAY)
check((statement.expires_at - Time.now - 90 * DAY).abs < 60)
equal(statement.expires_at, client.get_info(bucket, "statement.pdf").expires_at)
mail = get.call(client.create_link(bucket, "statement.pdf", expires_in: 60 * DAY, download_as: "Çıxarış.pdf"))
equal(["200", "application/pdf", "%PDF-1.7"], [mail.code, mail["content-type"], mail.body])
check(mail["content-disposition"].start_with?("attachment; filename=\"__xar__.pdf\"; filename*=UTF-8''%C3%87"))
equal("200", get.call(client.create_link(bucket, odd, expires_in: 60)).code)
put = URI(client.create_upload_link(bucket, "from-browser.txt", expires_in: 60))
equal("200", Net::HTTP.start(put.host, put.port) { |h| h.send_request("PUT", put.request_uri, "sent", "content-type" => "text/plain") }.code)
equal("sent", client.download(bucket, "from-browser.txt"))
uform = client.create_upload_form(bucket, key_prefix: "forms/", max_bytes: 1 << 20, content_type: "text/plain")
boundary = "----noglobe-ruby-test"
mbody = +""
uform["fields"].each { |fname, fvalue| mbody << "--#{boundary}\r\nContent-Disposition: form-data; name=\"#{fname}\"\r\n\r\n#{fvalue}\r\n" }
mbody << "--#{boundary}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"note.txt\"\r\nContent-Type: text/plain\r\n\r\nruby browser upload\r\n--#{boundary}--\r\n"
uuri = URI(uform["url"])
posted = Net::HTTP.start(uuri.host, uuri.port) { |h| h.send_request("POST", uuri.request_uri, mbody, "content-type" => "multipart/form-data; boundary=#{boundary}") }
equal("204", posted.code)
equal("ruby browser upload", client.download(bucket, "forms/note.txt"))
wrong = Noglobe::Client.new(**options, secret_key: "wrong")
fails(Noglobe::Error, 403, "AccessDenied") { wrong.get_info(bucket, odd) }
fails(Noglobe::Error, 403, "AccessDenied") { wrong.exists?(bucket, odd) }
fails(Noglobe::Error, 403, "SignatureDoesNotMatch") { wrong.download(bucket, odd) }
equal("403", get.call(wrong.create_link(bucket, odd, expires_in: 60)).code)

# ---- a list of more than one page, written by many threads
numbers = Queue.new
1001.times { |n| numbers << n }
20.times { numbers << nil }
Array.new(20) do
  Thread.new { while (n = numbers.pop) do client.upload(bucket, "many/ü+& #{n}", "") end }
end.each(&:join)
found = client.list(bucket, "many/").map(&:key)
equal([1001, 1001, true], [found.size, found.uniq.size, found.include?("many/ü+& 1000")])
first = client.list(bucket, "many/").next
check(first.size.zero? && first.etag && (first.last_modified - Time.now).abs < 60)
equal([], client.list(bucket, "nothing/").to_a)
2.times { equal(nil, client.delete(bucket, odd)) }
equal(false, client.exists?(bucket, odd))
# A child process does not use the connections of its parent.
if Process.respond_to?(:fork)
  child = fork { exit!(client.download(bucket, "rest") == "but this") }
  equal("but this", client.download(bucket, "rest"))
  check(Process.wait2(child)[1].success?)
end

# ---- administration
document = JSON.generate("Version" => "2012-10-17", "Statement" => [
  { "Effect" => "Allow", "Action" => "s3:GetObject", "Resource" => "arn:aws:s3:::#{bucket}/*" }
])
admin.set_policy(name: "read-ruby", document: document)
admin.create_user(name: "robot", policies: ["read-ruby"])
admin.create_group(name: "team")
admin.add_group_member("team", user: "robot")
equal(["robot"], admin.get_group("team")["members"])
equal(true, admin.simulate_policy(user: "robot", action: "s3:GetObject", resource: "arn:aws:s3:::#{bucket}/x")["allowed"])
key = admin.create_access_key("robot", description: "ruby")
robot = { endpoint: endpoint, access_key: key["access_key_id"], secret_key: key["secret_key"] }
equal("sent", Noglobe::Client.new(**robot).download(bucket, "from-browser.txt"))
fails(Noglobe::Error, 403, "AccessDenied") { Noglobe::Client.new(**robot).upload(bucket, "x", "x") }
fails(Noglobe::Error, 403, "AccessDenied") { Noglobe::Admin.new(**robot).list_users }
admin.set_access_key_status(key["access_key_id"], status: "inactive")
fails(Noglobe::Error, 403) { Noglobe::Client.new(**robot).download(bucket, "from-browser.txt") }
admin.delete_access_key(key["access_key_id"])
admin.remove_group_member("team", "robot")
admin.delete_group("team")
admin.delete_user("robot")
admin.delete_policy("read-ruby")
admin.set_bucket_lifecycle(bucket, rules: [{ id: "r", enabled: false, prefix: "", expire_days: 1 }])
equal(1, admin.get_bucket_lifecycle(bucket)["rules"][0]["expire_days"])
admin.set_bucket_tags(bucket, tags: { team: "media" })
equal({ "team" => "media" }, admin.get_bucket(bucket)["tags"])
admin.set_object_tags(bucket, key: "in.pdf", tags: { a: "b" })
equal(1, admin.list_object_versions(bucket, key: "in.pdf")["versions"].size)
equal(30, admin.get_cluster["scrub"]["days"])
equal(1, admin.request("GET", "/buckets")["buckets"].size)
fails(ArgumentError) { admin.get_bucket("") }
fails(Noglobe::Error, 409) { admin.delete_bucket(bucket) }
nil while admin.delete_objects(bucket, prefix: "many/")["more"]
client.list(bucket) { |file| client.delete(bucket, file.key) }
admin.delete_bucket(bucket)
e = fails(Noglobe::Error, 404) { admin.get_bucket(bucket) }
check(!e.message.empty?)
puts "ok"
