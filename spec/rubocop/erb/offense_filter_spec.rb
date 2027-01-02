# frozen_string_literal: true

RSpec.describe RuboCop::Erb::OffenseFilter do
  subject(:report) do
    RuboCop::Cop::Commissioner.new(cops, [], raise_error: true).investigate(processed_source)
  end

  let(:cops) do
    [RuboCop::Cop::Layout::ExtraSpacing, RuboCop::Cop::Layout::SpaceBeforeSemicolon].map do |cop|
      cop.new(RuboCop::ConfigLoader.default_configuration, autocorrect: true)
    end
  end

  let(:file_path) do
    'dummy.html.erb'
  end

  let(:processed_source) do
    RuboCop::Erb::RubyExtractor.call(source).first[:processed_source].tap do |extracted|
      extracted.config = RuboCop::ConfigLoader.default_configuration
    end
  end

  let(:rewritten) do
    corrector = RuboCop::Cop::Corrector.new(source)
    report.correctors.compact.each { |other| corrector.import!(other) }
    corrector.rewrite
  end

  let(:source) do
    RuboCop::ProcessedSource.new(template, 3.3, file_path)
  end

  context 'with spaces around tag boundaries' do
    let(:template) do
      '<%= foo   %>  <b>猫</b>  <%=   bar -%>'
    end

    it 'ignores spacing introduced by extraction' do
      expect(report.offenses).to be_empty
    end
  end

  context 'with extra spaces inside HERB tags' do
    let(:file_path) do
      'dummy.herb'
    end

    let(:template) do
      '🍵<%= foo   + 1 -%>  <b>猫</b>  <% bar ; baz %>'
    end

    it 'corrects only the Ruby spacing' do
      expect(report.offenses.map(&:cop_name)).to contain_exactly('Layout/ExtraSpacing', 'Layout/SpaceBeforeSemicolon')
      expect(rewritten).to eq('🍵<%= foo + 1 -%>  <b>猫</b>  <% bar; baz %>')
    end
  end

  context 'with a directive between tags' do
    let(:template) do
      '<%= foo %><%# rubocop:disable Layout/LineLength %>  <%= bar %>'
    end

    it 'ignores the gap spanning the directive' do
      expect(report.offenses).to be_empty
    end
  end

  context 'with an offense on a keyword and a correction spanning tags' do
    let(:cops) do
      [RuboCop::Cop::Style::IfUnlessModifier.new(RuboCop::ConfigLoader.default_configuration, autocorrect: true)]
    end

    let(:template) do
      '<% if ok %><b><%= value %></b><% end %>'
    end

    it 'reports the keyword without replacing the HTML' do
      expect(report.offenses.map { |offense| offense.location.source }).to eq(['if'])
      expect(rewritten).to eq(template)
    end
  end

  context 'with plain Ruby' do
    let(:processed_source) do
      source
    end

    let(:source) do
      RuboCop::ProcessedSource.new('foo   + 1 ; bar', 3.3, 'dummy.rb')
    end

    it 'still corrects both offenses' do
      expect(rewritten).to eq('foo + 1; bar')
    end
  end

  context 'with trailing whitespace in HTML and Ruby' do
    let(:cops) do
      [RuboCop::Cop::Layout::TrailingWhitespace.new(RuboCop::ConfigLoader.default_configuration, autocorrect: true)]
    end

    let(:template) do
      "<div>hello</div>   \n<%= render partial: 'menu', locals: { \n  portal: portal\n} %>\n"
    end

    it 'corrects only the Ruby trailing whitespace' do
      expect(report.offenses.map(&:cop_name)).to eq(['Layout/TrailingWhitespace'])
      expect(rewritten).to eq("<div>hello</div>   \n<%= render partial: 'menu', locals: {\n  portal: portal\n} %>\n")
    end
  end

  context 'with trailing whitespace in a HERB tag' do
    let(:cops) do
      [RuboCop::Cop::Layout::TrailingWhitespace.new(RuboCop::ConfigLoader.default_configuration, autocorrect: true)]
    end

    let(:file_path) do
      'dummy.herb'
    end

    let(:template) do
      "<div>猫</div>   \n<%= render partial: 'menu', locals: { \n  portal: portal\n} %>\n"
    end

    it 'corrects only the Ruby trailing whitespace' do
      expect(report.offenses.map(&:cop_name)).to eq(['Layout/TrailingWhitespace'])
      expect(rewritten).to eq("<div>猫</div>   \n<%= render partial: 'menu', locals: {\n  portal: portal\n} %>\n")
    end
  end

  context 'with extra blank lines in HTML and Ruby' do
    let(:cops) do
      [RuboCop::Cop::Layout::EmptyLines.new(RuboCop::ConfigLoader.default_configuration, autocorrect: true)]
    end

    let(:template) do
      "<div>a</div>\n\n\n<div>b</div>\n<%\n  foo = 1\n\n\n  bar = 2\n%>\n"
    end

    it 'corrects only the Ruby blank lines' do
      expect(report.offenses.map(&:cop_name)).to eq(['Layout/EmptyLines'])
      expect(rewritten).to eq("<div>a</div>\n\n\n<div>b</div>\n<%\n  foo = 1\n\n  bar = 2\n%>\n")
    end
  end

  context 'with blank lines around a Ruby block body' do
    let(:cops) do
      [
        RuboCop::Cop::Layout::EmptyLinesAroundBlockBody.new(
          RuboCop::ConfigLoader.default_configuration,
          autocorrect: true
        )
      ]
    end

    let(:template) do
      <<~ERB
        <% items.each do |item| %>

          <p><%= item %></p>
        <% end %>
        <%
          items.each do |item|

            puts item
          end
        %>
      ERB
    end

    it 'corrects only the Ruby block body' do
      expect(report.offenses.map(&:cop_name)).to eq(['Layout/EmptyLinesAroundBlockBody'])
      expect(rewritten).to eq(<<~ERB)
        <% items.each do |item| %>

          <p><%= item %></p>
        <% end %>
        <%
          items.each do |item|
            puts item
          end
        %>
      ERB
    end
  end

  context 'with an empty template' do
    let(:cops) do
      [RuboCop::Cop::Lint::EmptyFile.new(RuboCop::ConfigLoader.default_configuration)]
    end

    let(:template) do
      ''
    end

    it 'reports the empty file' do
      expect(report.offenses.map(&:cop_name)).to eq(['Lint/EmptyFile'])
    end
  end

  context 'with an HTML-only template' do
    let(:cops) do
      [RuboCop::Cop::Lint::EmptyFile.new(RuboCop::ConfigLoader.default_configuration)]
    end

    let(:template) do
      "<div>hello</div>\n"
    end

    it 'does not treat HTML as an empty file' do
      expect(report.offenses).to be_empty
    end
  end

  context 'with array alignment in HTML and Ruby' do
    let(:cops) do
      [RuboCop::Cop::Layout::ArrayAlignment.new(RuboCop::ConfigLoader.default_configuration, autocorrect: true)]
    end

    let(:template) do
      "<div>[1,\n  2]</div>\n<% x = [1,\n  2]\n%>\n"
    end

    it 'corrects only the Ruby array alignment' do
      expect(report.offenses.map(&:cop_name)).to eq(['Layout/ArrayAlignment'])
      expect(rewritten).to eq("<div>[1,\n  2]</div>\n<% x = [1,\n        2]\n%>\n")
    end
  end

  context 'with closing parenthesis indentation in HTML and Ruby' do
    let(:cops) do
      [
        RuboCop::Cop::Layout::ClosingParenthesisIndentation.new(
          RuboCop::ConfigLoader.default_configuration,
          autocorrect: true
        )
      ]
    end

    let(:template) do
      "<div>(foo\n  )</div>\n<% foo(\n  1\n  ) %>\n"
    end

    it 'corrects only the Ruby closing parenthesis' do
      expect(report.offenses.map(&:cop_name)).to eq(['Layout/ClosingParenthesisIndentation'])
      expect(rewritten).to eq("<div>(foo\n  )</div>\n<% foo(\n  1\n) %>\n")
    end
  end

  context 'with comment indentation in HTML and Ruby' do
    let(:cops) do
      [RuboCop::Cop::Layout::CommentIndentation.new(RuboCop::ConfigLoader.default_configuration, autocorrect: true)]
    end

    let(:template) do
      "<div>\n  # not ruby\n</div>\n<%\n    # indented comment\n  foo = 1\n%>\n"
    end

    it 'corrects only the Ruby comment indentation' do
      expect(report.offenses.map(&:cop_name)).to eq(['Layout/CommentIndentation'])
      expect(rewritten).to eq("<div>\n  # not ruby\n</div>\n<%\n  # indented comment\n  foo = 1\n%>\n")
    end
  end

  context 'with multiline hash braces in HTML and Ruby' do
    let(:cops) do
      [
        RuboCop::Cop::Layout::MultilineHashBraceLayout.new(
          RuboCop::ConfigLoader.default_configuration,
          autocorrect: true
        )
      ]
    end

    let(:template) do
      "<div>{ a: 1,\n  b: 2\n  }</div>\n<% x = { a: 1,\n  b: 2\n  }\n%>\n"
    end

    it 'corrects only the Ruby hash braces' do
      expect(report.offenses.map(&:cop_name)).to eq(['Layout/MultilineHashBraceLayout'])
      expect(rewritten).to eq("<div>{ a: 1,\n  b: 2\n  }</div>\n<% x = { a: 1,\n  b: 2}\n%>\n")
    end
  end
end
