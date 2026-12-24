# frozen_string_literal: true

RSpec.describe RuboCop::Erb::ERBSource do
  subject(:erb_source) do
    processed_source = RuboCop::ProcessedSource.new(source, 3.1, filename)
    RuboCop::Erb::RubyExtractor.call(processed_source).first[:processed_source]
  end

  let(:filename) do
    'dummy.html.erb'
  end

  describe '#herb_position_to_buffer_pos' do
    let(:source) do
      'café<%= x %>'
    end

    it 'returns a character offset, accounting for multi-byte characters in the line' do
      _range, node = erb_source.erb_node_offsets.first

      # `<%=` begins after the 4-character (5-byte) "café"; Herb reports a byte
      # column, so a naive conversion would land at 5.
      expect(erb_source.herb_position_to_buffer_pos(node.tag_opening.location.start))
        .to eq(source.index('<%='))
    end
  end

  describe '#erb_node_offsets' do
    let(:source) do
      "<%= t('日本語') %><%= foo %>"
    end

    it 'returns character ranges of tags after multi-byte Ruby code' do
      expect(erb_source.erb_node_offsets.map(&:first)).to eq([0...15, 15...(source.length)])
    end

    context 'with `case` and `when` in one tag' do
      let(:source) do
        "<% case\n   when foo %>\n<% end %>"
      end

      it 'covers the whole tag' do
        ranges = erb_source.erb_node_offsets.map(&:first)
        expect(ranges.flat_map(&:to_a)).to eq([*0...source.index("\n<% end"), *source.index('<% end')...source.length])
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
  end
end
