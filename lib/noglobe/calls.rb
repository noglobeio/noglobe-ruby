# frozen_string_literal: true

# Written by clients/generate.mjs from docs/api/openapi.json.
module Noglobe
  # The calls of the API; see Client.
  module Calls
    # Begin two-factor enrollment.
    def start_mfa_enrollment(current_password: nil)
      call("POST", path("/auth/mfa/enroll/start"), body: { "current_password" => current_password })
    end

    # Confirm two-factor enrollment.
    def finish_mfa_enrollment(enrollment_token:, code:)
      call("POST", path("/auth/mfa/enroll/finish"), body: { "enrollment_token" => enrollment_token, "code" => code })
    end

    # Who is signed in, and what they may administer.
    def get_session
      call("GET", path("/auth/session"))
    end

    # Change your password.
    def change_password(current_password:, new_password:)
      call("POST", path("/auth/password"), body: { "current_password" => current_password, "new_password" => new_password })
    end

    # Providers offered on the sign-in page.
    def list_sign_in_providers
      call("GET", path("/auth/providers"))
    end

    # List buckets.
    def list_buckets
      call("GET", path("/buckets"))
    end

    # Create a bucket.
    def create_bucket(name:, versioning: nil, object_lock: nil, encryption: nil)
      call("POST", path("/buckets"), body: { "name" => name, "versioning" => versioning, "object_lock" => object_lock, "encryption" => encryption })
    end

    # Details of a bucket.
    def get_bucket(bucket)
      call("GET", path("/buckets/{bucket}", bucket))
    end

    # Delete an empty bucket.
    def delete_bucket(bucket)
      call("DELETE", path("/buckets/{bucket}", bucket))
    end

    # Read the bucket policy.
    def get_bucket_policy(bucket)
      call("GET", path("/buckets/{bucket}/policy", bucket))
    end

    # Replace the bucket policy.
    def put_bucket_policy(bucket, document:)
      call("PUT", path("/buckets/{bucket}/policy", bucket), body: { "document" => document })
    end

    # Remove the bucket policy.
    def delete_bucket_policy(bucket)
      call("DELETE", path("/buckets/{bucket}/policy", bucket))
    end

    # Turn versioning on or suspend it.
    def set_bucket_versioning(bucket, enabled:)
      call("PUT", path("/buckets/{bucket}/versioning", bucket), body: { "enabled" => enabled })
    end

    # Encrypt new objects on disk.
    def set_bucket_encryption(bucket, enabled:)
      call("PUT", path("/buckets/{bucket}/encryption", bucket), body: { "enabled" => enabled })
    end

    # Turn object lock on, or change the default retention.
    def set_bucket_object_lock(bucket, default:)
      call("PUT", path("/buckets/{bucket}/object-lock", bucket), body: { "default" => default })
    end

    # Read the lifecycle rules.
    def get_bucket_lifecycle(bucket)
      call("GET", path("/buckets/{bucket}/lifecycle", bucket))
    end

    # Replace the lifecycle rules; an empty list removes them.
    def put_bucket_lifecycle(bucket, rules:)
      call("PUT", path("/buckets/{bucket}/lifecycle", bucket), body: { "rules" => rules })
    end

    # Replace the tags of a bucket.
    def put_bucket_tags(bucket, tags:)
      call("PUT", path("/buckets/{bucket}/tags", bucket), body: { "tags" => tags })
    end

    # Replace the rules for web pages of other origins; an empty list removes them.
    def put_bucket_cors(bucket, rules:)
      call("PUT", path("/buckets/{bucket}/cors", bucket), body: { "rules" => rules })
    end

    # Read the notification rules and what waits to be sent.
    def get_bucket_notifications(bucket)
      call("GET", path("/buckets/{bucket}/notifications", bucket))
    end

    # Replace the notification rules; the field queue is ignored.
    def put_bucket_notifications(bucket, rules:)
      call("PUT", path("/buckets/{bucket}/notifications", bucket), body: { "rules" => rules })
    end

    # Read the replication rules and what waits to be sent.
    def get_bucket_replication(bucket)
      call("GET", path("/buckets/{bucket}/replication", bucket))
    end

    # Replace the replication rules; the field queue is ignored.
    def put_bucket_replication(bucket, rules:)
      call("PUT", path("/buckets/{bucket}/replication", bucket), body: { "rules" => rules })
    end

    # Copy all objects again that the other side does not have.
    def sync_bucket_replication(bucket, id:)
      call("POST", path("/buckets/{bucket}/replication/sync", bucket), body: { "id" => id })
    end

    # List web hooks and S3 servers.
    def list_targets
      call("GET", path("/admin/targets"))
    end

    # Add a web hook or an S3 server.
    def create_target(name:, kind:, url:, region: nil, access_key: nil, secret: nil, ca: nil)
      call("POST", path("/admin/targets"), body: { "name" => name, "kind" => kind, "url" => url, "region" => region, "access_key" => access_key, "secret" => secret, "ca" => ca })
    end

    # Change a target.
    def put_target(target, kind:, url:, region: nil, access_key: nil, secret: nil, ca: nil)
      call("PUT", path("/admin/targets/{name}", target), body: { "kind" => kind, "url" => url, "region" => region, "access_key" => access_key, "secret" => secret, "ca" => ca })
    end

    # Remove a target that no bucket uses.
    def delete_target(target)
      call("DELETE", path("/admin/targets/{name}", target))
    end

    # Try to reach a target with its credentials.
    def test_target(target)
      call("POST", path("/admin/targets/{name}/test", target))
    end

    # Replace the tags of an object.
    def put_object_tags(bucket, key:, tags:)
      call("PUT", path("/buckets/{bucket}/object/tags", bucket), query: { "key" => key }, body: { "tags" => tags })
    end

    # Versions of one object, newest first.
    def list_object_versions(bucket, key:)
      call("GET", path("/buckets/{bucket}/versions", bucket), query: { "key" => key })
    end

    # Make a version the current one, or delete it for good.
    def change_object_version(bucket, key:, id:, action:)
      call("POST", path("/buckets/{bucket}/versions", bucket), body: { "key" => key, "id" => id, "action" => action })
    end

    # Objects hidden by a delete marker.
    def list_deleted_objects(bucket, prefix: nil, after: nil)
      call("GET", path("/buckets/{bucket}/deleted", bucket), query: { "prefix" => prefix, "after" => after })
    end

    # Bring a deleted object back.
    def undelete_object(bucket, key:, id:)
      call("POST", path("/buckets/{bucket}/undelete", bucket), body: { "key" => key, "id" => id })
    end

    # List one folder level.
    def list_objects(bucket, prefix: nil, after: nil)
      call("GET", path("/buckets/{bucket}/objects", bucket), query: { "prefix" => prefix, "after" => after })
    end

    # What people without an account can read.
    def get_sharing(bucket, key: nil)
      call("GET", path("/buckets/{bucket}/sharing", bucket), query: { "key" => key })
    end

    # Make an object, a folder or the bucket public or private.
    def set_public(bucket, path:, public:)
      call("PUT", path("/buckets/{bucket}/sharing/public", bucket), body: { "path" => path, "public" => public })
    end

    # Create a link to an object.
    def create_link(bucket, key:, seconds:, download:)
      call("POST", path("/buckets/{bucket}/sharing/links", bucket), body: { "key" => key, "seconds" => seconds, "download" => download })
    end

    # End a link.
    def end_link(bucket, id:)
      call("DELETE", path("/buckets/{bucket}/sharing/links", bucket), query: { "id" => id })
    end

    # Details of an object.
    def get_object_details(bucket, key:)
      call("GET", path("/buckets/{bucket}/object", bucket), query: { "key" => key })
    end

    # Upload an object (the body is its content).
    def put_object(bucket, data, key:, overwrite: nil)
      call("PUT", path("/buckets/{bucket}/object", bucket), query: { "key" => key, "overwrite" => overwrite }, data: data)
    end

    # Download an object.
    # With a block, it gets the content piece by piece; otherwise it is returned.
    def get_object(bucket, key:, version: nil, &block)
      call("GET", path("/buckets/{bucket}/download", bucket), query: { "key" => key, "version" => version }, raw: true, &block)
    end

    # Delete keys or a whole prefix, up to 500 objects per call.
    def delete_objects(bucket, keys: nil, prefix: nil)
      call("POST", path("/buckets/{bucket}/delete", bucket), body: { "keys" => keys, "prefix" => prefix })
    end

    # Unfinished multipart uploads.
    def list_uploads(bucket)
      call("GET", path("/buckets/{bucket}/uploads", bucket))
    end

    # Begin to upload a large object in parts.
    def begin_upload(bucket, key:, content_type: nil, overwrite: nil)
      call("POST", path("/buckets/{bucket}/uploads", bucket), body: { "key" => key, "content_type" => content_type, "overwrite" => overwrite })
    end

    # Abort a multipart upload.
    def abort_upload(bucket, key:, id:)
      call("DELETE", path("/buckets/{bucket}/uploads", bucket), query: { "key" => key, "id" => id })
    end

    # Upload one part (the body is its content): 5 MiB to 5 GiB, the last may be smaller.
    def upload_part(bucket, data, key:, id:, part:)
      call("PUT", path("/buckets/{bucket}/uploads/part", bucket), query: { "key" => key, "id" => id, "part" => part }, data: data)
    end

    # Make an object of the parts.
    def complete_upload(bucket, key:, id:, parts:, overwrite: nil)
      call("POST", path("/buckets/{bucket}/uploads/complete", bucket), body: { "key" => key, "id" => id, "parts" => parts, "overwrite" => overwrite })
    end

    # List users.
    def list_users
      call("GET", path("/iam/users"))
    end

    # Create a user.
    def create_user(name:, password: nil, policies: nil, groups: nil)
      call("POST", path("/iam/users"), body: { "name" => name, "password" => password, "policies" => policies, "groups" => groups })
    end

    # Details of a user.
    def get_user(user)
      call("GET", path("/iam/users/{name}", user))
    end

    # Delete a user.
    def delete_user(user)
      call("DELETE", path("/iam/users/{name}", user))
    end

    # Enable or disable a user.
    def set_user_status(user, status:)
      call("POST", path("/iam/users/{name}/status", user), body: { "status" => status })
    end

    # Set a user's password.
    def set_user_password(user, password:)
      call("POST", path("/iam/users/{name}/password", user), body: { "password" => password })
    end

    # Remove a user's second factor.
    def reset_user_mfa(user)
      call("POST", path("/iam/users/{name}/mfa/reset", user))
    end

    # Attach a policy.
    def attach_user_policy(user, policy:)
      call("POST", path("/iam/users/{name}/policies", user), body: { "policy" => policy })
    end

    # Detach a policy.
    def detach_user_policy(user, policy)
      call("DELETE", path("/iam/users/{name}/policies/{policy}", user, policy))
    end

    # Open sessions of a user.
    def list_user_sessions(user)
      call("GET", path("/iam/users/{name}/sessions", user))
    end

    # End a session.
    def end_session(session_id)
      call("DELETE", path("/iam/sessions/{id}", session_id))
    end

    # List a user's access keys.
    def list_user_keys(user)
      call("GET", path("/iam/users/{name}/keys", user))
    end

    # Create an access key or service account.
    def create_key(user, description: nil, expires_in_days: nil, policy: nil)
      call("POST", path("/iam/users/{name}/keys", user), body: { "description" => description, "expires_in_days" => expires_in_days, "policy" => policy })
    end

    # Enable or disable a key.
    def set_key_status(key_id, status:)
      call("POST", path("/iam/keys/{id}/status", key_id), body: { "status" => status })
    end

    # Delete a key.
    def delete_key(key_id)
      call("DELETE", path("/iam/keys/{id}", key_id))
    end

    # List groups.
    def list_groups
      call("GET", path("/iam/groups"))
    end

    # Create a group.
    def create_group(name:)
      call("POST", path("/iam/groups"), body: { "name" => name })
    end

    # Details of a group.
    def get_group(group)
      call("GET", path("/iam/groups/{name}", group))
    end

    # Delete a group.
    def delete_group(group)
      call("DELETE", path("/iam/groups/{name}", group))
    end

    # Add a member.
    def add_group_member(group, user:)
      call("POST", path("/iam/groups/{name}/members", group), body: { "user" => user })
    end

    # Remove a member.
    def remove_group_member(group, user)
      call("DELETE", path("/iam/groups/{name}/members/{user}", group, user))
    end

    # Attach a policy.
    def attach_group_policy(group, policy:)
      call("POST", path("/iam/groups/{name}/policies", group), body: { "policy" => policy })
    end

    # Detach a policy.
    def detach_group_policy(group, policy)
      call("DELETE", path("/iam/groups/{name}/policies/{policy}", group, policy))
    end

    # List policies.
    def list_policies
      call("GET", path("/iam/policies"))
    end

    # Create or change a policy.
    def put_policy(name:, document:)
      call("POST", path("/iam/policies"), body: { "name" => name, "document" => document })
    end

    # A policy with its versions.
    def get_policy(policy)
      call("GET", path("/iam/policies/{name}", policy))
    end

    # Delete a policy.
    def delete_policy(policy)
      call("DELETE", path("/iam/policies/{name}", policy))
    end

    # Check a document without saving.
    def check_policy(document:)
      call("POST", path("/iam/policy-check"), body: { "document" => document })
    end

    # Known actions, conditions and operators.
    def get_policy_catalogue
      call("GET", path("/iam/policy-catalogue"))
    end

    # Would this request be allowed?.
    def simulate(user:, action:, resource:, context: nil)
      call("POST", path("/iam/simulate"), body: { "user" => user, "action" => action, "resource" => resource, "context" => context })
    end

    # List providers.
    def list_identity_providers
      call("GET", path("/iam/identity-providers"))
    end

    # Add a provider.
    def create_identity_provider(display_name:, enabled:, issuer:, client_id:, scopes:, username_claim:, create_users:, id: nil, client_secret: nil, groups_claim: nil, group_mappings: nil, default_groups: nil, remove_client_secret: nil)
      call("POST", path("/iam/identity-providers"), body: { "display_name" => display_name, "enabled" => enabled, "issuer" => issuer, "client_id" => client_id, "scopes" => scopes, "username_claim" => username_claim, "create_users" => create_users, "id" => id, "client_secret" => client_secret, "groups_claim" => groups_claim, "group_mappings" => group_mappings, "default_groups" => default_groups, "remove_client_secret" => remove_client_secret })
    end

    # A provider.
    def get_identity_provider(provider)
      call("GET", path("/iam/identity-providers/{id}", provider))
    end

    # Change a provider.
    def put_identity_provider(provider, display_name:, enabled:, issuer:, client_id:, scopes:, username_claim:, create_users:, id: nil, client_secret: nil, groups_claim: nil, group_mappings: nil, default_groups: nil, remove_client_secret: nil)
      call("PUT", path("/iam/identity-providers/{id}", provider), body: { "display_name" => display_name, "enabled" => enabled, "issuer" => issuer, "client_id" => client_id, "scopes" => scopes, "username_claim" => username_claim, "create_users" => create_users, "id" => id, "client_secret" => client_secret, "groups_claim" => groups_claim, "group_mappings" => group_mappings, "default_groups" => default_groups, "remove_client_secret" => remove_client_secret })
    end

    # Remove a provider.
    def delete_identity_provider(provider)
      call("DELETE", path("/iam/identity-providers/{id}", provider))
    end

    # Read a provider's configuration.
    def test_identity_provider(issuer:)
      call("POST", path("/iam/identity-provider-test"), body: { "issuer" => issuer })
    end

    # Findings for the security center.
    def get_security_overview
      call("GET", path("/security/overview"))
    end

    # Every access key.
    def list_all_keys
      call("GET", path("/security/keys"))
    end

    # Every open session.
    def list_all_sessions
      call("GET", path("/security/sessions"))
    end

    # Version and disks of this node.
    def get_system_info
      call("GET", path("/system/info"))
    end

    # Nodes, disks and repairs.
    def get_cluster
      call("GET", path("/cluster"))
    end

    # Declare a missing disk lost.
    def declare_disk_lost(disk_id:)
      call("POST", path("/cluster/lost-disks"), body: { "disk_id" => disk_id })
    end

    # Remove a stopped node.
    def remove_node(node)
      call("DELETE", path("/cluster/nodes/{id}", node))
    end

    # Check all stored data now.
    def check_disks
      call("POST", path("/cluster/scrub"))
    end

    # Start or stop moving data to disks and nodes that were added.
    def rebalance(running:)
      call("POST", path("/cluster/rebalance"), body: { "running" => running })
    end
  end
end
