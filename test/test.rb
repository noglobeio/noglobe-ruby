# frozen_string_literal: true

# ruby test/test.rb: needs a fresh test instance whose root user has no second
# factor yet, in NOGLOBE_TEST_ADDRESS and NOGLOBE_TEST_PASSWORD.
require "stringio"
require "tempfile"
require_relative "../lib/noglobe"

def check(what, ok)
  raise "failed: #{what}" unless ok
end

def fails(status, code)
  yield
rescue Noglobe::Error => e
  check("#{e.message}, not #{code}", [e.status, e.code] == [status, code])
else
  raise "no error"
end

check("RFC 6238", Noglobe.totp("GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ", Time.at(59)) == "287082")
address = ENV["NOGLOBE_TEST_ADDRESS"]
password = ENV["NOGLOBE_TEST_PASSWORD"]
unless address
  puts "ok, without a server"
  exit
end

c = Noglobe::Client.new(address)
begin
  c.login("root", "wrong password")
  raise "no error"
rescue Noglobe::Error => e
  check("wrong password", e.status == 401)
end
check("enrollment", c.login("root", password)["status"] == "mfa_enrollment_required")
e = c.start_mfa_enrollment
done = c.finish_mfa_enrollment(enrollment_token: e["enrollment_token"], code: Noglobe.totp(e["secret"]))

b = "ruby-test"
k = "a b/ü?+.txt"
c.create_bucket(name: b, versioning: true)
c.put_object(b, "one", key: k)
fails(409, "ObjectExists") { c.put_object(b, "two", key: k) }
c.put_object(b, StringIO.new("two"), key: k, overwrite: true)
check("content", c.get_object(b, key: k) == "two")
Tempfile.create("noglobe") do |f|
  f.write("xé")
  f.rewind
  f.getbyte
  c.put_object(b, f, key: "file")
end
check("rest of a file", c.get_object(b, key: "file") == "é".b)

id = c.begin_upload(b, key: "large")["id"]
pieces = ["1" * (5 << 20), "2" * 100]
parts = pieces.each_with_index.map do |p, i|
  { "part" => i + 1, "etag" => c.upload_part(b, p, key: "large", id: id, part: i + 1)["etag"] }
end
c.complete_upload(b, key: "large", id: id, parts: parts)
got = +""
seen = 0
c.get_object(b, key: "large") { |s| got << s; seen += 1 }
check("upload in parts", got == pieces.join && seen > 1)
check("versions", c.list_object_versions(b, key: k)["versions"].size == 2)
fails(404, "NoSuchKey") { c.get_object(b, key: "none") }

link = c.create_link(b, key: k, seconds: 600, download: false)
check("link", Net::HTTP.get(URI(address + link["address"])) == "two")
c.set_public(b, path: k, public: true)
check("public", c.get_sharing(b)["public"].size == 1)
c.put_object_tags(b, key: k, tags: { "a" => "b" })
check("tags", c.get_object_details(b, key: k)["tags"] == { "a" => "b" })
c.put_bucket_lifecycle(b, rules: [{ "id" => "r", "enabled" => true, "prefix" => "", "expire_days" => 3 }])
check("lifecycle", c.get_bucket_lifecycle(b)["rules"][0]["expire_days"] == 3)
c.create_user(name: "robot")
key = c.create_key("root", description: "ruby")
check("settings", c.s3_options(key)[:secret_access_key] == key["secret_key"])
c.delete_key(key["access_key_id"])
c.reset_user_mfa("robot")
c.delete_user("robot")
c.logout
fails(401, "Unauthenticated") { c.list_buckets }
c.login("root", password, recovery_code: done["recovery_codes"][0])
check("signed in again", c.list_buckets["buckets"].size == 1)
puts "ok"
