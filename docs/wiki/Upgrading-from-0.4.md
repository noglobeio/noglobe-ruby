# Upgrading from 0.4

Version 0.5 is a new library with the same name. It needs a noglobe server of version 0.5 or newer.
Version 0.4 of the library keeps working with this server, so you can update the server first and your
programs later.

## Why there is no login any more

Version 0.4 signed in with the name and the password of a person, often with the secret of the second
factor too, and then had a session that ended. For files it needed an S3 SDK besides. A program is not a
person: now it has an access key. It signs each request, may do only what its policy allows, and can be
disabled without touching a user. The library also stores files and makes links itself.

`Noglobe::Client` is now for files and links, `Noglobe::Admin` for the administration.

## Step by step

1. Update the server to 0.5.
2. Make a key for each program. For files: **Connect an application** on the page of the bucket. For
   administration: a key with a policy of its own, see
   [Administration](Administration.md#the-key-it-needs).
3. Give the program the two parts of the key instead of the password and the TOTP secret. Then change this
   password if other people or programs know it.
4. Set the new version in the `Gemfile` and run `bundle update noglobe`.
5. Replace `Noglobe::Client.new("https://...")`, `login` and `logout`:

   ```ruby
   require "noglobe"

   key = {
     endpoint: "https://files.example.com",
     access_key: ENV.fetch("NOGLOBE_ACCESS_KEY"),
     secret_key: ENV.fetch("NOGLOBE_SECRET_KEY")
   }
   storage = Noglobe::Client.new(**key) # files and links
   admin = Noglobe::Admin.new(**key)    # everything else
   ```

6. Change the names in the tables below, and read the part about what behaves differently.

## Files and links

| 0.4 | 0.5 |
|---|---|
| `put_object(bucket, data, key: key)` | `Client#upload(bucket, key, data)` |
| `get_object(bucket, key: key)`, also with a block | `Client#download(bucket, key)`, also with a block |
| `get_object` with `version:` | none; use an S3 SDK |
| `get_object_details(bucket, key: key)` | `Client#get_info(bucket, key)` |
| `list_objects(bucket, prefix:, after:)`, one folder and one page | `Client#list(bucket, prefix)`, everything under the prefix, all pages |
| `begin_upload`, `upload_part`, `complete_upload` | `Client#upload_file` up to 5 GiB; an S3 SDK for more |
| `s3_options` with the S3 SDK | not needed; the settings of an S3 SDK are in [Clients and SDKs](https://noglobe.io/docs/clients.html) |

## Administration

These calls have new names and the same arguments. All of them are in `Noglobe::Admin`:

| 0.4 | 0.5 |
|---|---|
| `put_bucket_policy` | `set_bucket_policy` |
| `put_bucket_lifecycle` | `set_bucket_lifecycle` |
| `put_bucket_tags` | `set_bucket_tags` |
| `put_bucket_cors` | `set_bucket_cors` |
| `put_bucket_notifications` | `set_bucket_notifications` |
| `put_bucket_replication` | `set_bucket_replication` |
| `put_object_tags` | `set_object_tags` |
| `put_target` | `update_target` |
| `undelete_object` | `restore_deleted_object` |
| `set_public` | `set_public_access` |
| `create_link` | `create_share_link`, or `Client#create_link` |
| `end_link` | `delete_share_link` |
| `list_uploads` | `list_unfinished_uploads` |
| `create_key` | `create_access_key` |
| `list_user_keys` | `list_user_access_keys` |
| `list_all_keys` | `list_access_keys` |
| `set_key_status` | `set_access_key_status` |
| `delete_key` | `delete_access_key` |
| `list_all_sessions` | `list_sessions` |
| `end_session` | `delete_session` |
| `put_policy` | `set_policy` |
| `check_policy` | `validate_policy` |
| `simulate` | `simulate_policy` |
| `put_identity_provider` | `update_identity_provider` |
| `check_disks` | `start_disk_check` |
| `rebalance` | `set_rebalancing` |

All other calls keep their names. These are gone, because they belong to a person who signs in: `login`,
`logout`, `get_session`, `change_password`, `start_mfa_enrollment`, `finish_mfa_enrollment`,
`list_sign_in_providers` and `Noglobe.totp`.

## What behaves differently

- **An upload now replaces** a file with the same key. `put_object` refused that with the code
  `ObjectExists`. For the old behaviour use `overwrite: false`; the code is then `PreconditionFailed`.
- The message of a `Noglobe::Error` is only the sentence of the server. Before, the code and the status
  were in it too. Use `code` and `status`; `request_id` is new.
- `Client#get_info`, `list` and `upload` return objects with methods, such as `info.size`, instead of
  hashes. Answers of `Noglobe::Admin` are still hashes with strings as keys.
- Requests that can be repeated without harm are repeated when the connection breaks, see
  [Errors and retries](Errors-and-retries.md#what-is-repeated).
- One object can now be used by many threads.
- The option `timeout:` is gone, `ca_file:` still exists. In 0.4 only the authorities in `ca_file:`
  were trusted, now it adds to those of the system.
