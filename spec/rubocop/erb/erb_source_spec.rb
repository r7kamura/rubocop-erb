# frozen_string_literal: true

RSpec.describe RuboCop::Erb::ERBSource do
  subject(:erb_source) do
    processed_source = RuboCop::ProcessedSource.new(source, 3.1, filename)
    RuboCop::Erb::RubyExtractor.call(processed_source).first[:processed_source]
  end

  let(:filename) do
    'dummy.html.erb'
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
end
