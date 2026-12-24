# rubocop-erb

[![test](https://github.com/r7kamura/rubocop-erb/actions/workflows/test.yml/badge.svg)](https://github.com/r7kamura/rubocop-erb/actions/workflows/test.yml)

[RuboCop](https://github.com/rubocop/rubocop) plugin for ERB templates.

## Installation

Install the gem and add to the application's Gemfile by executing:

```
bundle add rubocop-erb
```

If bundler is not being used to manage dependencies, install the gem by executing:

```
gem install rubocop-erb
```

## Usage

Add `rubocop-erb` to `plugins` in your `.rubocop.yml`.

```yaml
plugins:
  - rubocop-erb
```

Now RuboCop also inspects ERB templates.

```
$ bundle exec rubocop app/views/posts/index.html.erb
Inspecting 1 file
C

Offenses:

app/views/posts/index.html.erb:1:4: C: [Correctable] Style/NegatedIf: Favor unless over if for negative conditions.
<% if !@posts.empty? %> ...
   ^^^^^^^^^^^^^^^^^^^^
app/views/posts/index.html.erb:2:23: C: [Correctable] Style/StringLiterals: Prefer single-quoted strings when you don't need string interpolation or special symbols.
  <%= render partial: "post", collection: @posts %>
                      ^^^^^^

1 file inspected, 2 offenses detected, 2 offenses autocorrectable
```

## Related projects

- [rubocop-haml](https://github.com/r7kamura/rubocop-haml)
- [rubocop-slim](https://github.com/r7kamura/rubocop-slim)
