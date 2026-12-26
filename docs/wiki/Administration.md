# Administration

`Noglobe::Admin` does what the web console does: buckets, users, groups, access keys, policies, rules
and the cluster. Use it to set up storage from a program. For files and links there is
[`Noglobe::Client`](Files.md).

Names that say what a call is about come first, everything else by keyword. Answers are hashes with
strings as keys. Lists are in a field of the answer:

```ruby
require "noglobe"

admin = Noglobe::Admin.new(
  endpoint: "https://files.example.com",
  access_key: ENV.fetch("NOGLOBE_ACCESS_KEY"),
  secret_key: ENV.fetch("NOGLOBE_SECRET_KEY")
)

admin.list_buckets["buckets"].each { |bucket| puts "#{bucket["name"]}: #{bucket["objects"]} files" }
```

`endpoint` is the address of the console. On most servers it is the same as for files. The examples on
this page continue this program.

## The key it needs

Give this key only to the program that administers, never to one that stores files.

- **Buckets and their settings:** the same rights as for files, those that begin with `s3:`.
- **Users, groups, keys, policies and the cluster:** the key must have **a policy of its own** that names
  actions which begin with `iam:` or `admin:`. A key without one gets `AccessDenied`, also if it belongs to
  root.

Make the key in the console as somebody who has these rights, signed in with a second factor. The policy
for the examples on this page, apart from the deleting at the end:

```json
{ "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Action": ["s3:ListAllMyBuckets", "s3:ListBucket", "s3:CreateBucket", "s3:PutBucketTagging",
               "s3:GetLifecycleConfiguration", "s3:PutLifecycleConfiguration",
               "iam:CreatePolicy", "iam:CreateUser", "iam:AttachUserPolicy", "iam:CreateServiceAccount",
               "iam:ListAccessKeys", "iam:UpdateAccessKey"],
    "Resource": "*" }] }
```

Such a key works without a second factor, so store it like the password of an administrator, and let it
expire. It cannot change the user it belongs to, and it cannot give others `iam:` or `admin:` rights that
it does not have. All actions are in the policy editor of the console and in
[Users and policies](https://noglobe.io/docs/users-and-policies.html).

## Common tasks

### A bucket

```ruby
begin
  admin.create_bucket(name: "statements")
rescue Noglobe::Error => e
  raise unless e.code == "BucketAlreadyOwnedByYou" # it is there already
end
admin.set_bucket_tags("statements", tags: { "team" => "billing" })
```

### An access key for an application

A key belongs to a user, and may do what the user may do **and** its own policy allows. Make a user for the
applications, without a password, so nobody can sign in with it. Then make a key for each application:

```ruby
require "json"

document = JSON.generate(
  "Version" => "2012-10-17",
  "Statement" => [{
    "Effect" => "Allow",
    "Action" => ["s3:PutObject", "s3:GetObject"],
    "Resource" => "arn:aws:s3:::statements/*"
  }]
)

admin.set_policy(name: "statements-store-and-read", document: document)
admin.create_user(name: "billing", policies: ["statements-store-and-read"])

key = admin.create_access_key("billing", description: "statement mailer", policy: document, expires_in_days: 365)
puts key["access_key_id"]
secret = key["secret_key"] # store it now, the server does not show it again
```

`document` is JSON as a string. Rights for all files of a bucket end in `/*`; the right to list,
`s3:ListBucket`, is for the bucket itself: `arn:aws:s3:::statements`. Without `expires_in_days` the key works
until it is disabled or deleted. Links end with the key that made them.

### Access keys

```ruby
admin.list_user_access_keys("billing")["access_keys"].each do |k|
  puts "#{k["access_key_id"]} #{k["description"]} #{k["status"]}"
end

admin.set_access_key_status(key["access_key_id"], status: "inactive") # or "active"
```

To replace a key without a pause: make a new one, give it to the application, then disable the old one.
Remember that this ends the links that were made with the old key.

### Rules that delete files

If files are always kept for the same time, the bucket can do it for all of them:

```ruby
admin.set_bucket_lifecycle("statements", rules: [
  { id: "old-statements", enabled: true, prefix: "2026/", expire_days: 90 }
])
puts admin.get_bucket_lifecycle("statements")["rules"].size
```

This replaces all rules; an empty list removes them. For a time that is different for each file use
`expires_in` of [`upload`](Files.md#how-long-a-file-is-kept).

### Delete

```ruby
admin.delete_access_key(key["access_key_id"])
admin.delete_user("billing")
admin.delete_policy("statements-store-and-read")

nil while admin.delete_objects("statements", prefix: "2026/")["more"]
admin.delete_bucket("statements")
```

`delete_objects` takes up to 1000 `keys:`, or a `prefix:` that ends in `/`. It deletes a part at a time and
says with `more` whether there is something left. A bucket must be empty before it can be deleted.

This part needs `iam:DeleteServiceAccount`, `iam:DeleteUser`, `iam:DeletePolicy`, `s3:DeleteObject`,
`s3:ListBucket` and `s3:DeleteBucket`.

## All calls

What is optional has `nil` here. The fields of each request and answer are in
[the reference of the management API](https://noglobe.io/docs/api-reference.html).

### Buckets

| Call | |
|---|---|
| `list_buckets` | List buckets |
| `create_bucket(name:, versioning: nil, object_lock: nil, encryption: nil)` | Create a bucket |
| `get_bucket(bucket)` | Details of a bucket |
| `delete_bucket(bucket)` | Delete an empty bucket |
| `get_bucket_policy(bucket)` | Read the bucket policy |
| `set_bucket_policy(bucket, document:)` | Replace the bucket policy |
| `delete_bucket_policy(bucket)` | Remove the bucket policy |
| `set_bucket_versioning(bucket, enabled:)` | Turn versioning on or suspend it |
| `set_bucket_encryption(bucket, enabled:)` | Encrypt new objects on disk |
| `set_bucket_object_lock(bucket, default:)` | Turn object lock on, or change the default retention |
| `get_bucket_lifecycle(bucket)` | Read the lifecycle rules |
| `set_bucket_lifecycle(bucket, rules:)` | Replace the lifecycle rules; an empty list removes them |
| `set_bucket_tags(bucket, tags:)` | Replace the tags of a bucket |
| `set_bucket_cors(bucket, rules:)` | Replace the rules for web pages of other origins; an empty list removes them |
| `get_bucket_notifications(bucket)` | Read the notification rules and what waits to be sent |
| `set_bucket_notifications(bucket, rules:)` | Replace the notification rules; the field queue is ignored |
| `get_bucket_replication(bucket)` | Read the replication rules and what waits to be sent |
| `set_bucket_replication(bucket, rules:)` | Replace the replication rules; the field queue is ignored |
| `sync_bucket_replication(bucket, id:)` | Copy all objects again that the other side does not have |
| `get_sharing(bucket, key: nil)` | What people without an account can read |
| `set_public_access(bucket, path:, public:)` | Make an object, a folder or the bucket public or private |
| `create_share_link(bucket, key:, seconds:, download:)` | Create a link to an object |
| `delete_share_link(bucket, id:)` | End a link |

### Files in a bucket

| Call | |
|---|---|
| `set_object_tags(bucket, key:, tags:)` | Replace the tags of an object |
| `list_object_versions(bucket, key:)` | Versions of one object, newest first |
| `change_object_version(bucket, key:, id:, action:)` | Make a version the current one, or delete it for good |
| `list_deleted_objects(bucket, prefix: nil, after: nil)` | Objects hidden by a delete marker |
| `restore_deleted_object(bucket, key:, id:)` | Bring a deleted object back |
| `delete_objects(bucket, keys: nil, prefix: nil)` | Delete up to 1000 keys, or a folder: repeat it while more is true |
| `list_unfinished_uploads(bucket)` | Unfinished multipart uploads |
| `abort_upload(bucket, key:, id:)` | Abort a multipart upload |

### Users and groups

| Call | |
|---|---|
| `list_users` | List users |
| `create_user(name:, password: nil, policies: nil, groups: nil)` | Create a user |
| `get_user(user)` | Details of a user |
| `delete_user(user)` | Delete a user |
| `set_user_status(user, status:)` | Enable or disable a user |
| `set_user_password(user, password:)` | Set a user's password |
| `reset_user_mfa(user)` | Remove a user's second factor |
| `attach_user_policy(user, policy:)` | Attach a policy |
| `detach_user_policy(user, policy)` | Detach a policy |
| `list_user_sessions(user)` | Open sessions of a user |
| `delete_session(session_id)` | End a session |
| `list_groups` | List groups |
| `create_group(name:)` | Create a group |
| `get_group(group)` | Details of a group |
| `delete_group(group)` | Delete a group |
| `add_group_member(group, user:)` | Add a member |
| `remove_group_member(group, user)` | Remove a member |
| `attach_group_policy(group, policy:)` | Attach a policy |
| `detach_group_policy(group, policy)` | Detach a policy |
| `list_sessions` | Every open session |

### Access keys and policies

| Call | |
|---|---|
| `list_user_access_keys(user)` | List a user's access keys |
| `create_access_key(user, description: nil, expires_in_days: nil, policy: nil)` | Create an access key or service account |
| `set_access_key_status(key_id, status:)` | Enable or disable a key |
| `delete_access_key(key_id)` | Delete a key |
| `list_policies` | List policies |
| `set_policy(name:, document:)` | Create or change a policy |
| `get_policy(policy)` | A policy with its versions |
| `delete_policy(policy)` | Delete a policy |
| `validate_policy(document:)` | Check a document without saving |
| `get_policy_catalogue` | Known actions, conditions and operators |
| `simulate_policy(user:, action:, resource:, context: nil)` | Would this request be allowed? |
| `list_access_keys` | Every access key |

### Targets for notifications and replication

| Call | |
|---|---|
| `list_targets` | List web hooks and S3 servers |
| `create_target(name:, kind:, url:, region: nil, access_key: nil, secret: nil, ca: nil)` | Add a web hook or an S3 server |
| `update_target(target, kind:, url:, region: nil, access_key: nil, secret: nil, ca: nil)` | Change a target |
| `delete_target(target)` | Remove a target that no bucket uses |
| `test_target(target)` | Try to reach a target with its credentials |

### Sign-in with other systems

| Call | |
|---|---|
| `list_identity_providers` | List providers |
| `create_identity_provider(display_name:, enabled:, issuer:, client_id:, scopes:, username_claim:, create_users:, id: nil, client_secret: nil, groups_claim: nil, group_mappings: nil, default_groups: nil, remove_client_secret: nil)` | Add a provider |
| `get_identity_provider(provider)` | A provider |
| `update_identity_provider(provider, display_name:, enabled:, issuer:, client_id:, scopes:, username_claim:, create_users:, id: nil, client_secret: nil, groups_claim: nil, group_mappings: nil, default_groups: nil, remove_client_secret: nil)` | Change a provider |
| `delete_identity_provider(provider)` | Remove a provider |
| `test_identity_provider(issuer:)` | Read a provider's configuration |

### Server and cluster

| Call | |
|---|---|
| `get_security_overview` | Findings for the security center |
| `get_system_info` | Version and disks of this node |
| `get_cluster` | Nodes, disks and repairs |
| `declare_disk_lost(disk_id:)` | Declare a missing disk lost |
| `remove_node(node)` | Remove a stopped node |
| `start_disk_check` | Check all stored data now |
| `set_rebalancing(running:)` | Start or stop moving data to disks and nodes that were added |

## Any other call

`request` sends any request of the management API. The path is what comes after `/_noglobe/v1`:

```text
request(method, path, query: {}, body: nil)      returns the answer
```

```ruby
answer = admin.request("GET", "/buckets")
puts answer["buckets"].size

admin.request("POST", "/buckets", body: { name: "photos" })
admin.request("DELETE", "/buckets/photos")
```

`body` is sent as JSON, `query` is encoded for you. In the path, encode names with special characters
yourself. Only `GET` is repeated when the connection breaks, see
[Errors and retries](Errors-and-retries.md#what-is-repeated).
