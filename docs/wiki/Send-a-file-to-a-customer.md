# Send a file to a customer

A company makes a statement as a PDF each month and mails every customer a link to it. The customer
opens it without an account. This page shows the whole case, first as a script for cron, then in
Rails.

1. The application makes or receives the PDF.
2. It stores the PDF in the bucket `statements` and says that it is kept for 90 days.
3. It makes a link that works for 30 days and puts it into the mail.
4. After 30 days the link ends, after 90 days the server deletes the file. Nobody has to clean up.

You need the bucket `statements` and an access key that may store files, read them and create links:
[Getting started](Getting-started.md#2-make-a-bucket-and-a-key).

## What a link protects

- The bucket is private. A link opens one file, and changing anything in it makes it invalid.
- **Whoever has the link can open the file**, also when the mail is forwarded. Send it only to the
  customer. Do not write links into logs.
- The key of the file and the name for saving can be read in the link. `2026/12/customer-1842.pdf`
  shows the number of the customer. Never use a name, a mail address or a number of an account.
- One link cannot be ended alone. Deleting the file ends all links to it, disabling the access key
  ends all links made with it. More in [Links](Links.md#ending-a-link-early).
- For very sensitive files do not mail a link to the file. Mail one to your application, let the
  customer sign in there, and make a link for a few minutes: see
  [A short link after signing in](#a-short-link-after-signing-in).

## A script for cron

This script stores one PDF and prints the link. Save it as `send_statement.rb`:

```ruby
# Usage: ruby send_statement.rb 1842 2026-12 customer-1842.pdf
require "noglobe"

DAY = 86_400 # seconds

customer, month, path = ARGV
abort "Usage: send_statement.rb CUSTOMER YEAR-MONTH FILE" unless path

storage = Noglobe::Client.new(
  endpoint: "https://files.example.com",
  access_key: ENV.fetch("NOGLOBE_ACCESS_KEY"),
  secret_key: ENV.fetch("NOGLOBE_SECRET_KEY")
)

begin
  key = "#{month.tr("-", "/")}/customer-#{customer}.pdf"
  storage.upload_file("statements", key, path, expires_in: 90 * DAY)
  puts storage.create_link("statements", key, expires_in: 30 * DAY, download_as: "Statement #{month}.pdf")
rescue Noglobe::Error => e
  abort "The storage refused it: #{e.message} (#{e.code}, request #{e.request_id})"
rescue SystemCallError, SocketError, IOError, Timeout::Error, OpenSSL::SSL::SSLError => e
  abort "The storage cannot be reached, or the file cannot be read: #{e.message}"
end
```

`abort` writes to the error output and ends with the status 1, so cron and scripts notice it. cron does
not have the variables of your terminal; set `NOGLOBE_ACCESS_KEY` and `NOGLOBE_SECRET_KEY` in the
crontab or in a file that only this user can read.

**Running it twice** does no harm: the same customer and month give the same key, so the file is
replaced, not stored a second time. Its 90 days begin again. Links that were sent before still work and
show the new file.

## In Rails

This code was run with Active Job, Action Mailer and Action Controller 6.1 and Ruby 2.6 against a noglobe
server. It was not run inside a complete Rails application, and not with a newer Rails.

The example has a model `Statement` that belongs to a `Customer`. It has the date `month`, the time
`mailed_at`, and a method `to_pdf` that returns the PDF as a string, made with the library of your
choice. A `Customer` has a `number` and an `email`.

### Set it up

Add `gem "noglobe"` to the `Gemfile`. One object for the whole application is enough, also with many
threads and several workers:

```ruby
# config/initializers/noglobe.rb
STORAGE = Noglobe::Client.new(
  endpoint: "https://files.example.com",
  access_key: ENV.fetch("NOGLOBE_ACCESS_KEY"),
  secret_key: ENV.fetch("NOGLOBE_SECRET_KEY")
)
```

### The job

Storing the file and sending the mail belong into a job. It may take a while, and it can be tried
again:

```ruby
# app/jobs/send_statement_job.rb
class SendStatementJob < ApplicationJob
  retry_on SystemCallError, SocketError, IOError, Timeout::Error, wait: 1.minute, attempts: 10
  retry_on Noglobe::Error, wait: 10.minutes, attempts: 3

  def perform(statement)
    return if statement.mailed_at

    key = "#{statement.month.strftime("%Y/%m")}/customer-#{statement.customer.number}.pdf"
    STORAGE.upload("statements", key, statement.to_pdf, expires_in: 90.days)
    link = STORAGE.create_link("statements", key, expires_in: 30.days,
                               download_as: "Statement #{statement.month.strftime("%B %Y")}.pdf")

    StatementMailer.ready(statement, link).deliver_now
    statement.update!(mailed_at: Time.current)
  end
end
```

Start it with `SendStatementJob.perform_later(statement)`.

**Running it twice.** The same statement always has the same key, so the file is only replaced. The mail
is not sent again, because of `mailed_at`. One gap remains: if the process stops after the mail and
before `update!`, the next attempt sends the mail once more. A second mail is better than none.

### The mail

```ruby
# app/mailers/statement_mailer.rb
class StatementMailer < ApplicationMailer
  def ready(statement, link)
    @link = link
    mail to: statement.customer.email, subject: "Your statement for #{statement.month.strftime("%B %Y")}"
  end
end
```

```erb
<%# app/views/statement_mailer/ready.text.erb %>
Your statement is ready:

<%= @link %>

The link works for 30 days. Please do not forward this mail: whoever has the link can open the
statement.
```

In an HTML mail write `<%= link_to "Open the statement", @link %>`.

### Errors

- **The server cannot be reached.** The library itself tries three times within a few seconds. Then the
  first `retry_on` runs the job again every minute, until it has run ten times.
- **The server refuses**, for example because the key was disabled. Trying again helps only after
  somebody has repaired it, so the job tries three times in all. After that the error goes to the queue
  as a failed job and to your error reports. `code` and `request_id` say what happened, see
  [Errors and retries](Errors-and-retries.md).
- **A wrong argument** is an `ArgumentError`. It is a mistake in the program and is not repeated.

### A short link after signing in

For files that a forwarded mail must not open, mail a link to this page of your application instead. It
makes a link for five minutes after the customer has signed in:

```ruby
# app/controllers/statements_controller.rb
class StatementsController < ApplicationController
  before_action :authenticate_customer!

  def download
    statement = current_customer.statements.find(params[:id])
    key = "#{statement.month.strftime("%Y/%m")}/customer-#{statement.customer.number}.pdf"
    link = STORAGE.create_link("statements", key, expires_in: 5.minutes,
                               download_as: "Statement #{statement.month.strftime("%B %Y")}.pdf")
    redirect_to link, allow_other_host: true
  end
end
```

```ruby
# config/routes.rb
Rails.application.routes.draw do
  get "statements/:id/download", to: "statements#download", as: :download_statement
end
```

`authenticate_customer!` and `current_customer` are those of your sign-in, for example Devise with a
model `Customer`. Looking for the statement in `current_customer.statements` is what keeps customers
from opening those of others. `allow_other_host` says that the link may lead to another address, which
newer versions of Rails want to know.

The browser downloads the file directly from the storage, so it does not keep your application busy.
