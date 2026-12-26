# rubocop-erb

A [RuboCop](https://github.com/rubocop/rubocop) plugin for linting and autocorrecting Ruby code embedded in ERB templates.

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

RuboCop now inspects Ruby code embedded in ERB templates, including files with the `.herb` extension such as `app/views/posts/index.html.herb`. Here is a Rails view in `app/views/posts/index.html.erb`.

```erb
<% @posts.each do |post| %>
  <%= link_to post.title, post, :class => "title" %>
<% end %>
```

```console
$ bundle exec rubocop app/views/posts/index.html.erb
Inspecting 1 file
C

Offenses:

app/views/posts/index.html.erb:2:33: C: [Correctable] Style/HashSyntax: Use the new Ruby 1.9 hash syntax.
  <%= link_to post.title, post, :class => "title" %>
                                ^^^^^^^^^
app/views/posts/index.html.erb:2:43: C: [Correctable] Style/StringLiterals: Prefer single-quoted strings when you don't need string interpolation or special symbols.
  <%= link_to post.title, post, :class => "title" %>
                                          ^^^^^^^

1 file inspected, 2 offenses detected, 2 offenses autocorrectable
```

Run `bundle exec rubocop -a app/views/posts/index.html.erb` to correct both offenses.

```erb
<% @posts.each do |post| %>
  <%= link_to post.title, post, class: 'title' %>
<% end %>
```

### Disabling cops

Write RuboCop directives in ERB comments (`<%# ... %>`).

At the end of a line:

```erb
<%= link_to "Home", root_path %> <%# rubocop:disable Style/StringLiterals %>
```

For the next statement (RuboCop 1.90 or later):

```erb
<%# rubocop:disable-next Style/StringLiterals %>
<%= link_to "Home", root_path %>
```

For a range of lines:

```erb
<%# rubocop:disable Style/StringLiterals %>
<%= link_to "Home", root_path %>
<%= link_to "About", about_path %>
<%# rubocop:enable Style/StringLiterals %>
```

## Related projects

- [rubocop-haml](https://github.com/r7kamura/rubocop-haml)
- [rubocop-slim](https://github.com/r7kamura/rubocop-slim)
