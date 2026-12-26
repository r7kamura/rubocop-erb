# frozen_string_literal: true

RSpec.describe RuboCop::Erb::ERBSource do
  subject(:erb_source) do
    processed_source = RuboCop::ProcessedSource.new(source, 3.1, filename)
    RuboCop::Erb::RubyExtractor.call(processed_source).first[:processed_source]
  end

  let(:filename) do
    'dummy.html.erb'
  end

  describe '#comments' do
    subject(:report) do
      RuboCop::Cop::Commissioner.new([redundant_directive_cop], [], raise_error: true).investigate(erb_source)
    end

    before do
      erb_source.config = config
      erb_source.registry = RuboCop::Cop::Registry.global
    end

    let(:config) do
      RuboCop::ConfigLoader.default_configuration
    end

    let(:redundant_directive_cop) do
      string_literals_cop = RuboCop::Cop::Style::StringLiterals.new(config)
      offenses = RuboCop::Cop::Commissioner.new([string_literals_cop]).investigate(erb_source).offenses
      RuboCop::Cop::Lint::RedundantCopDisableDirective.new(config, { autocorrect: true }, offenses)
    end

    let(:rewritten) do
      corrector = RuboCop::Cop::Corrector.new(RuboCop::ProcessedSource.new(source, 3.1))
      report.correctors.compact.each { |other| corrector.import!(other) }
      corrector.rewrite
    end

    context 'with an ERB comment in which only one of the disabled cops is unnecessary' do
      let(:source) do
        <<~ERB
          <%# rubocop:disable Style/StringLiterals, Layout/SpaceAroundOperators %>
          <%= "a" %>
        ERB
      end

      it 'reports the unnecessary cop at its position without changing the comment' do
        expect(report.offenses.map { |offense| offense.location.begin_pos })
          .to eq([source.index('Layout/SpaceAroundOperators')])
        expect(rewritten).to eq(source)
      end
    end
  end

  describe '#range_within_ruby_content?' do
    let(:source) do
      '<%= foo %>'
    end

    it 'is true for a range entirely inside the tag content' do
      start = source.index('foo')
      expect(erb_source.range_within_ruby_content?(start, start + 3)).to be(true)
    end

    it 'is false for a range that covers the opening delimiter' do
      expect(erb_source.range_within_ruby_content?(0, 3)).to be(false)
    end

    context 'with multi-byte Ruby code before the tag' do
      let(:source) do
        "<%= t('日本語') %><%= foo %>"
      end

      it 'is true for a range entirely inside the tag content' do
        start = source.index('foo')
        expect(erb_source.range_within_ruby_content?(start, start + 3)).to be(true)
      end
    end

    context 'with `case` and `when` in one tag' do
      let(:source) do
        "<% case\n   when foo %>\n<% end %>"
      end

      it 'is true for a range across them' do
        expect(erb_source.range_within_ruby_content?(source.index('case'), source.index(' %>'))).to be(true)
      end
    end
  end

  describe '#comment_config' do
    subject(:disabled_lines) do
      (1..source.lines.size).reject do |line|
        erb_source.comment_config.cop_enabled_at_line?('Style/StringLiterals', line)
      end
    end

    before do
      erb_source.config = RuboCop::ConfigLoader.default_configuration
      erb_source.registry = RuboCop::Cop::Registry.global
    end

    context 'with directives in ERB comments on their own lines' do
      let(:source) do
        <<~ERB
          <%# rubocop:disable Style/StringLiterals %>
          <%= "a" %>
          <%# rubocop:enable Style/StringLiterals %>
          <%= "b" %>
        ERB
      end

      it 'disables the cop between them' do
        expect(disabled_lines).to eq([1, 2, 3])
      end
    end

    context 'with a directive in an ERB comment before Ruby code on the same line' do
      let(:source) do
        <<~ERB
          <%# rubocop:disable Style/StringLiterals %><%= "a" %>
          <%= "b" %>
        ERB
      end

      it 'disables the cop on the line' do
        expect(disabled_lines).to eq([1])
      end
    end

    context 'with a directive in an ERB comment after multi-byte characters' do
      let(:source) do
        <<~ERB
          日本語 <%= "a" %> <%# rubocop:disable Style/StringLiterals %>
          <%= "b" %>
        ERB
      end

      it 'disables the cop on the line' do
        expect(disabled_lines).to eq([1])
      end
    end

    context 'with `disable-next` in an ERB comment before a block' do
      let(:source) do
        <<~ERB
          <%# rubocop:disable-next Style/StringLiterals %>
          <% foo.each do |x| %>
            <%= "a" %>
          <% end %>
          <%= "b" %>
        ERB
      end

      it 'disables the cop in the whole block' do
        expect(disabled_lines).to eq([2, 3, 4])
      end
    end

    context 'with text that looks like a directive outside of ERB comments' do
      let(:source) do
        <<~ERB
          # rubocop:disable Style/StringLiterals
          <%%# rubocop:disable Style/StringLiterals %>
          <%= "a" %>
        ERB
      end

      it 'does not disable the cop' do
        expect(disabled_lines).to eq([])
      end
    end
  end

  describe 'directives in Ruby comments inside tags' do
    subject(:offenses) do
      cops = [
        RuboCop::Cop::Lint::CopDirectiveSyntax,
        RuboCop::Cop::Style::StringLiterals
      ].map { |cop_class| cop_class.new(config) }
      RuboCop::Cop::Commissioner.new(cops, [], raise_error: true).investigate(erb_source).offenses
    end

    before do
      erb_source.config = config
      erb_source.registry = RuboCop::Cop::Registry.global
    end

    let(:config) do
      RuboCop::ConfigLoader.default_configuration
    end

    let(:directive_syntax_offenses) do
      offenses.select { |offense| offense.cop_name == 'Lint/CopDirectiveSyntax' }
    end

    let(:string_literals_offenses) do
      offenses.select { |offense| offense.cop_name == 'Style/StringLiterals' && !offense.disabled? }
    end

    context 'with a directive at the end of a tag' do
      let(:source) do
        <<~ERB
          <%= "hello" # rubocop:disable Style/StringLiterals %>
        ERB
      end

      it 'does not report a malformed directive' do
        expect(directive_syntax_offenses).to be_empty
      end

      it 'disables the cop on the line' do
        expect(string_literals_offenses).to be_empty
      end

      it 'ends the comment range at the closing delimiter' do
        comment = erb_source.comments.find { |comment| comment.text.include?('rubocop:') }
        expect([comment.source_range.begin_pos, comment.source_range.end_pos])
          .to eq([source.index('# rubocop'), source.index('%>')])
      end
    end

    context 'with a semicolon written at the end of the directive' do
      let(:source) do
        <<~ERB
          <%= "hello" # rubocop:disable Style/StringLiterals; %>
        ERB
      end

      it 'reports the malformed directive at the comment' do
        expect(directive_syntax_offenses.map { |offense| offense.location.begin_pos })
          .to eq([source.index('# rubocop')])
      end
    end

    context 'with a directive missing the cop name' do
      let(:source) do
        <<~ERB
          <%= "hello" # rubocop:disable %>
        ERB
      end

      it 'reports the malformed directive at the comment' do
        expect(directive_syntax_offenses.map { |offense| [offense.location.line, offense.location.column] })
          .to eq([[1, source.index('# rubocop')]])
        expect(directive_syntax_offenses.first.message).to include('The cop name is missing.')
      end
    end

    context 'with another tag after the directive on the same line' do
      let(:source) do
        <<~ERB
          <%= "hello" # rubocop:disable Style/StringLiterals %><%= "world" %>
        ERB
      end

      it 'does not report a malformed directive' do
        expect(directive_syntax_offenses).to be_empty
      end

      it 'disables the cop for both tags on the line' do
        expect(string_literals_offenses).to be_empty
      end
    end

    context 'with multi-byte characters before and after the directive' do
      let(:source) do
        <<~ERB
          <p>日本語</p><%= "こんにちは" # rubocop:disable Style/StringLiterals %><%= "世界" %>
        ERB
      end

      it 'does not report a malformed directive' do
        expect(directive_syntax_offenses).to be_empty
      end

      it 'disables the cop on the line' do
        expect(string_literals_offenses).to be_empty
      end
    end

    context 'with a multi-byte character and a semicolon written at the end of the directive' do
      let(:source) do
        <<~ERB
          <p>日本語</p><%= "こんにちは" # rubocop:disable Style/StringLiterals; %>
        ERB
      end

      it 'reports the malformed directive at the character position of the comment' do
        expect(directive_syntax_offenses.map { |offense| [offense.location.begin_pos, offense.location.column] })
          .to eq([[source.index('# rubocop'), source.index('# rubocop')]])
      end
    end
  end
end
