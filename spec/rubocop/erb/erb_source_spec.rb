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

    context 'with a trim ERB comment in which only one of the disabled cops is unnecessary' do
      let(:source) do
        <<~ERB
          <%#- rubocop:disable Style/StringLiterals, Layout/SpaceAroundOperators -%>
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

    context 'with directives in trim ERB comments' do
      let(:source) do
        <<~ERB
          <%#- rubocop:disable Style/StringLiterals -%>
          <%= "a" %>
          <%#- rubocop:enable Style/StringLiterals -%>
          <%= "b" %>
        ERB
      end

      it 'disables the cop between them' do
        expect(disabled_lines).to eq([1, 2, 3])
      end
    end

    context 'with `disable-next` in a trim ERB comment' do
      let(:source) do
        <<~ERB
          <%#- rubocop:disable-next Style/StringLiterals -%>
          <%= "a" %>
          <%= "b" %>
        ERB
      end

      it 'disables the cop on the next line only' do
        expect(disabled_lines).to eq([2])
      end
    end

    context 'with directives on lines inside multi-line ERB comments' do
      let(:source) do
        <<~ERB
          <%#
            # rubocop:disable Style/StringLiterals
          %>
          <%= "a" %>
          <%#
            # rubocop:enable Style/StringLiterals
          %>
          <%= "b" %>
        ERB
      end

      it 'disables the cop between them' do
        expect(disabled_lines).to eq([2, 3, 4, 5, 6])
      end
    end

    context 'with `disable-next` on a line inside a multi-line ERB comment' do
      let(:source) do
        <<~ERB
          <%#
            # rubocop:disable-next Style/StringLiterals
          %>
          <%= "a" %>
          <%= "b" %>
        ERB
      end

      it 'disables the cop on the next statement only' do
        expect(disabled_lines).to eq([4])
      end
    end

    context 'with explanatory text that mentions a directive' do
      let(:source) do
        <<~ERB
          <%# Example: # rubocop:disable Style/StringLiterals %>
          <%#
            Example: # rubocop:disable Style/StringLiterals
            rubocop:disable Style/StringLiterals
          %>
          <%= "a" %>
        ERB
      end

      it 'does not disable the cop' do
        expect(disabled_lines).to eq([])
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
end
