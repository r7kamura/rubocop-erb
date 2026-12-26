# frozen_string_literal: true

RSpec.describe RuboCop::Erb::RubyExtractor do
  describe '.call' do
    subject do
      described_class.call(processed_source).first[:processed_source]
    end

    let(:transformed_source) do
      subject.buffer.source
    end

    let(:parser_engine) do
      env_value = ENV.fetch('PARSER_ENGINE', nil)
      env_value == '' ? nil : env_value&.to_sym
    end

    let(:processed_source) do
      if parser_engine
        RuboCop::ProcessedSource.new(
          source,
          3.3,
          file_path,
          parser_engine: parser_engine
        )
      else
        RuboCop::ProcessedSource.new(
          source,
          3.1,
          file_path
        )
      end
    end

    let(:file_path) do
      'dummy.erb'
    end

    context 'with simple source' do
      let(:source) do
        ''
      end

      it 'passes on the parser_engine' do
        next 'Running without passing a parser engine' unless parser_engine

        expect(subject.parser_engine).to eq(parser_engine)
      end
    end

    context 'with a .herb file' do
      let(:source) do
        '<%= foo %>'
      end

      let(:file_path) do
        'dummy.html.herb'
      end

      it 'extracts Ruby code in the same way as a .erb file' do
        expect(transformed_source).to eql '    foo  ;'
      end
    end

    context 'with a .herb.yml file' do
      subject do
        described_class.call(processed_source)
      end

      let(:source) do
        '<%= foo %>'
      end

      let(:file_path) do
        'dummy.herb.yml'
      end

      it 'leaves the file to RuboCop' do
        expect(subject).to be_nil
      end
    end

    context 'with multiple inline tags' do
      let(:source) do
        '<% if true %><%= b %><% end %>'
      end

      it 'inserts semicolons between the expressions' do
        expect(transformed_source).to eql '   if true  ;    b  ;   end  ;'
        expect(transformed_source.length).to be source.length
      end
    end

    context 'with a comment tag' do
      let(:source) do
        '<%# a %>'
      end

      it 'ignores comments' do
        expect(transformed_source).to eql '        '
        expect(transformed_source.length).to be source.length
      end
    end

    context 'with an escape tag' do
      let(:source) do
        '<%% a %%>'
      end

      it 'ignores escapes' do
        expect(transformed_source).to eql '       ; '
        expect(transformed_source.length).to be source.length
      end
    end

    context 'with multiple non-Ruby lines' do
      let(:source) do
        <<~ERB
          <div>
            <p>Paragraph</p>
          </div>
        ERB
      end

      let(:expected_source) do
        <<~ERB.tr('_', ' ')
          _____
            ________________
          ______
        ERB
      end

      it 'preserves line breaks' do
        expect(transformed_source).to eql expected_source
        expect(transformed_source.length).to be source.length
        expect(transformed_source.split("\n").map(&:length)).to eql expected_source.split("\n").map(&:length)
      end
    end

    context 'with a multi-byte character in non-Ruby content' do
      let(:source) do
        '<div>🎉</div><%= foo %>'
      end

      it 'collapses the blanked multi-byte run so following positions stay aligned' do
        expect(transformed_source).to eql "#{' ' * 16}foo  ;"
        expect(transformed_source.length).to be source.length
        expect(transformed_source.index('foo')).to be source.index('foo')
      end
    end

    context 'with CRLF line breaks in a comment tag' do
      let(:source) do
        source_with_lf.gsub("\n", "\r\n")
      end

      let(:source_with_lf) do
        <<~ERB
          <%#
            a
          %>
          <%= foo %>
        ERB
      end

      it 'keeps positions aligned with the buffer and line breaks in the raw source' do
        expect(transformed_source.length).to be source_with_lf.length
        expect(transformed_source.index('foo')).to be source_with_lf.index('foo')
        expect(subject.template_source).to eql source_with_lf
        expect(subject.raw_source.scan("\r\n").length).to be 4
      end
    end

    context 'with an invalid byte sequence' do
      subject do
        described_class.call(processed_source)
      end

      let(:source) do
        "<p>\xFF</p><%= foo %>"
      end

      it 'leaves the file to RuboCop' do
        expect(subject).to be_nil
      end
    end

    context 'with a syntax error' do
      let(:source) do
        '<% x '
      end

      it 'does not raise an error' do
        expect { subject }.not_to raise_error
      end
    end
  end
end
