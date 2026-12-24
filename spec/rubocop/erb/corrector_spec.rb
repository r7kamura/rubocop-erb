# frozen_string_literal: true

RSpec.describe RuboCop::Erb::Corrector do
  # A non-ERB-department cop whose corrections would otherwise be discarded when
  # they touch non-Ruby content.
  let(:cop) do
    RuboCop::Cop::Layout::CaseIndentation.new(RuboCop::Config.new).tap do |cop|
      cop.instance_variable_set(:@processed_source, erb_source)
    end
  end

  let(:corrector) do
    RuboCop::Cop::Corrector.new(cop)
  end

  let(:erb_source) do
    processed_source = RuboCop::ProcessedSource.new(source, 3.1, 'dummy.html.erb')
    RuboCop::Erb::RubyExtractor.call(processed_source).first[:processed_source]
  end

  let(:source) do
    "<% case x %>\n      <% when 1 %>\n<% end %>\n"
  end

  # The whitespace + opening tag (`<% `) on line 2, from line start through the
  # `when` keyword -- the range Layout/CaseIndentation hands the corrector.
  let(:range) do
    line = erb_source.buffer.line_range(2)
    Parser::Source::Range.new(erb_source.buffer, line.begin_pos, line.begin_pos + 9)
  end

  describe '#empty?' do
    def replace(
      text,
      replacement,
      corrector = self.corrector
    )
      start = source.index(text)
      corrector.replace(Parser::Source::Range.new(erb_source.buffer, start, start + text.length), replacement)
    end

    context 'when removing an escape would close the tag early' do
      let(:source) do
        '<%= "%\>" %>'
      end

      it 'reports the offense as uncorrectable even without autocorrection' do
        cop = RuboCop::Cop::Style::RedundantStringEscape.new
        offenses = RuboCop::Cop::Commissioner.new([cop]).investigate(erb_source).offenses

        expect(offenses.size).to eq(1)
        expect(offenses.first).not_to be_correctable
      end
    end

    context 'when adding indentation before an opening delimiter' do
      let(:source) do
        '<%= foo %>'
      end

      it 'keeps the whitespace outside the tag' do
        replace('', '  ')
        expect(corrector).not_to be_empty
      end
    end

    context 'when changing an opening delimiter' do
      let(:source) do
        '<% -foo %>'
      end

      it 'rejects a change from <% to <%-' do
        replace(' -', '-')
        expect(corrector).to be_empty
      end
    end

    context 'when changing a closing delimiter' do
      let(:source) do
        '<% foo %>'
      end

      it 'rejects a change from %> to -%>' do
        replace('foo ', 'foo-')
        expect(corrector).to be_empty
      end
    end

    context 'with multiple edits in one tag' do
      let(:source) do
        '<%= "%xy>" %>'
      end

      it 'rejects edits that jointly create a delimiter' do
        replace('x', '')
        replace('y', '')
        expect(corrector).to be_empty
      end

      it 'checks edits merged from separate offenses of one cop' do
        other = RuboCop::Cop::Corrector.new(cop)
        replace('x', '')
        replace('y', '', other)
        combined = RuboCop::Cop::Corrector.new(erb_source)
        combined.merge!(corrector)
        combined.merge!(other)
        expect(combined).to be_empty
      end

      it 'skips edits that create a delimiter with those of another cop' do
        other = RuboCop::Cop::Corrector.new(cop)
        replace('x', '')
        replace('y', '', other)
        expect(corrector).not_to be_empty
        expect(other).not_to be_empty

        combined = RuboCop::Cop::Corrector.new(RuboCop::ProcessedSource.new(source, 3.1))
        combined.import!(corrector)
        expect { combined.import!(other) }.to raise_error(Parser::ClobberingError)
        expect(combined.rewrite).to eq('<%= "%y>" %>')
      end
    end

    context 'with safe edits in multiple tags' do
      let(:source) do
        'Café<%= "é" %><%= foo -%>'
      end

      it 'accepts multibyte text and Symbol replacements' do
        replace('"é"', '"café"')
        replace('foo', :bar)
        expect(corrector).not_to be_empty
      end
    end

    context 'with a tag split across Herb nodes' do
      let(:source) do
        "<% case\nwhen foo %>x<% end %>"
      end

      it 'accepts a safe replacement' do
        replace('foo', 'bar')
        expect(corrector).not_to be_empty
      end
    end
  end

  describe '#import!' do
    subject(:rewritten) do
      correctors.each { |other| combined.import!(other) }
      combined.rewrite
    end

    let(:source) do
      source_before
    end

    let(:combined) do
      RuboCop::Cop::Corrector.new(RuboCop::ProcessedSource.new(source, 3.1))
    end

    let(:correctors) do
      cop_classes.map do |cop_class|
        cop = cop_class.new(RuboCop::ConfigLoader.default_configuration, autocorrect: true)
        RuboCop::Cop::Commissioner.new([cop]).investigate(erb_source).correctors.first
      end
    end

    let(:cop_classes) do
      [RuboCop::Cop::Layout::SpaceInsideParens, RuboCop::Cop::Style::RedundantParentheses]
    end

    context 'when cops delete overlapping ranges at both ends of an expression' do
      let(:source_before) do
        <<~ERB
          <%= ( b && c ) %>
        ERB
      end

      let(:source_after) do
        <<~ERB
          <%= b && c %>
        ERB
      end

      it 'keeps the expression' do
        expect(rewritten).to eq(source_after)
      end

      it 'keeps the expression in the reverse order' do
        cop_classes.reverse!
        expect(rewritten).to eq(source_after)
      end
    end

    context 'when the expression is assigned to a variable' do
      let(:source_before) do
        <<~ERB
          <% a = ( b && c ) %>
          <%= a %>
        ERB
      end

      let(:source_after) do
        <<~ERB
          <% a = b && c %>
          <%= a %>
        ERB
      end

      it 'keeps the right-hand side' do
        expect(rewritten).to eq(source_after)
      end
    end

    context 'when line breaks are CRLF' do
      let(:source) do
        source_before.gsub("\n", "\r\n")
      end

      let(:source_before) do
        <<~ERB
          <ul>
            <li>1</li>
            <li>2</li>
            <li>3</li>
            <li>4</li>
            <li>5</li>
          </ul>
          <%= ( b && c ) %>
        ERB
      end

      let(:source_after) do
        <<~ERB
          <ul>
            <li>1</li>
            <li>2</li>
            <li>3</li>
            <li>4</li>
            <li>5</li>
          </ul>
          <%= b && c %>
        ERB
      end

      it 'corrects the same range as with LF' do
        expect(rewritten).to eq(source_after)
      end
    end

    context 'when an edit conflicts with an already imported one' do
      let(:source_before) do
        <<~ERB
          <%= foo + bar %>
        ERB
      end

      let(:source_after) do
        <<~ERB
          <%= foo + baz %>
        ERB
      end

      def edit(edits)
        edits.each_with_object(RuboCop::Cop::Corrector.new(cop)) do |(text, replacement), corrector|
          start = source.index(text)
          corrector.replace(Parser::Source::Range.new(erb_source.buffer, start, start + text.length), replacement)
        end
      end

      it 'imports none of the edits' do
        combined.import!(edit('bar' => 'baz'))
        expect { combined.import!(edit('bar' => 'quux', 'foo' => 'qux')) }.to raise_error(Parser::ClobberingError)
        expect(combined.rewrite).to eq(source_after)
      end
    end
  end

  describe '#whitespace_indent_adjustment (reshaping a correction that crosses into a tag)' do
    subject(:adjustment) do
      corrector.send(:whitespace_indent_adjustment, range, attributes)
    end

    context 'with a whitespace replacement that reaches into the opening tag' do
      let(:attributes) do
        { replacement: ' ' * 6 }
      end

      it 'shrinks the range to the leading whitespace and preserves the tag' do
        new_range, new_attributes = adjustment
        tag_start = erb_source.buffer.line_range(2).begin_pos + 6

        # The reshaped range stops at the `<%`, so the tag is never overwritten.
        expect(new_range.end_pos).to eq(tag_start)
        # The replacement is reduced by the preserved `<% ` prefix (3 chars).
        expect(new_attributes[:replacement]).to eq('   ')
      end
    end

    context 'with a non-whitespace replacement' do
      let(:attributes) do
        { replacement: 'x' * 6 }
      end

      it 'returns nil so the correction is not treated as a benign re-indent' do
        expect(adjustment).to be_nil
      end
    end

    context 'when the attributes hash has none of the expected content keys' do
      let(:attributes) do
        {}
      end

      it 'fails safe and returns nil rather than assuming whitespace-only' do
        expect(adjustment).to be_nil
      end
    end
  end
end
