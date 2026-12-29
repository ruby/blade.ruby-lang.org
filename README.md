# blade.ruby-lang.org

The archive of the Ruby mailing lists: ruby-list, ruby-dev, ruby-core and
ruby-talk. This Rails app serves https://archive.ruby-lang.org.

It once served https://blade.ruby-lang.org too, for several months, but couldn't
keep up with some 2.9 million requests a week. In September 2026,
[that address went back](https://github.com/ruby/ruby-infra-recipe/pull/89) to
an S3 bucket of text files, one for each message.

## Development

You need PostgreSQL, and the Ruby in `.ruby-version`.

```
% bin/setup --skip-server
% bin/rails tailwindcss:build
% bin/dev
```

While changing the views, keep `bin/rails tailwindcss:watch` running to update
the CSS.

A new database has no messages. The importer can read raw mails from files such
as `tmp/ruby-list/1`:

```
% bin/rails runner bin/import_mails --local --list ruby-list --from 1 --to 100
```

To run the tests and the linter:

```
% bin/rails test:system test
% bin/rubocop
```

### Icons

`app/assets/images/icons.svg` is generated from the
[Heroicons](https://v1.heroicons.com) npm package. To add an icon, add its name
to `icons/build.js`, and commit the new file. Only this needs Node.js:

```
% cd icons
% npm ci
% npm run build
```

## Heroku

The app runs in the `ruby-core` team.

| | Production | Staging |
|---|---|---|
| App | `blade-ruby-lang` | `staging-blade-ruby-lang` |
| Dynos | Performance-M, autoscaled | 1 Basic |
| Postgres | Standard-0 | Essential-0, without messages |

### Terraform

The apps are defined in
[ruby/ruby-infra-recipe](https://github.com/ruby/ruby-infra-recipe):

- `heroku/blade_ruby_lang.tf` and `heroku/staging_blade_ruby_lang.tf` have
  the stacks, dyno types, add-ons and domains. Change those there rather than
  with the `heroku` command.
- `cdn/archive.tf` has Fastly, which serves https://blade.ruby-lang.org from
  an S3 bucket of text files, and `/mcp` there from blade-mcp. The service is
  still named archive.ruby-lang.org, but that address doesn't go through Fastly.

Config vars, Preboot and the number of production dynos aren't managed there.

### Deploying

Merging to `main` deploys to staging. To release what is on staging:

```
% heroku pipelines:promote -a staging-blade-ruby-lang --to blade-ruby-lang
```

`bin/heroku-release` migrates the database in each release. To go back to an
earlier release, which doesn't undo database migrations:

```
% heroku releases -a blade-ruby-lang
% heroku rollback v123 -a blade-ruby-lang
```

Production has [Preboot](https://devcenter.heroku.com/articles/preboot) on.
The old version keeps serving for a few minutes after a release, and both
versions use the same database meanwhile.

## Import

In production, the raw mails come from S3.

```
% heroku run bash -a blade-ruby-lang
~ $ ./bin/rails runner bin/import_mails --list ruby-list --from 1001 --to 2000
```

## Full-text search

Heroku Postgres limits which extensions can be used, which matters for
Japanese. Tested in December 2026 on Postgres 18:

| | Essential-0 | Standard-0 |
|---|---|---|
| `pg_trgm` | works | works |
| `pg_bigm` | listed, but can't be created | not available |
| `tsvector` (no extension needed, used by [blade-mcp](https://github.com/ruby/blade-mcp)) | works | works |
| PGroonga | not available | not available |

Search uses `ILIKE` with a `pg_trgm` index on `messages.body`. It finds exact
text in both languages, but the index needs 3 letters or digits in a row. So
a search with only 2-character words, such as 例外 or `GC`, is refused, as it
would read every message.

Options for shorter words:

- **Bigrams in plain SQL.** Without `pg_bigm`, a function that splits Japanese
  text into pairs of characters can be indexed with GIN. With 3,000
  messages copied 10 times, 例外 took 4 ms instead of 850 ms. Longer words were
  sometimes slow, so those should stay with `pg_trgm`.
- **`tsvector`**, the
  [full-text search](https://www.postgresql.org/docs/current/textsearch.html)
  that is part of Postgres itself. It finds whole English words such
  as `GC`, and is fast unless it ranks the results of a common word. It doesn't
  split Japanese into words, so it found only 2 of the 56 messages with 例外
  among those 3,000. blade-mcp uses it for the same archive, and splits Japanese
  into pairs of characters in Ruby first (`lib/blade_mcp/bigram.rb`), which gets
  around that.
- **A database outside Heroku** that allows `pg_bigm` or PGroonga.
