# frozen_string_literal: true

RSpec.describe RuboCop::Erb::BlockEndNewline do
  subject(:report) do
    RuboCop::Cop::Commissioner.new([cop]).investigate(processed_source)
  end

  let(:cop) do
    RuboCop::Cop::Layout::BlockEndNewline.new(RuboCop::ConfigLoader.default_configuration, autocorrect: true)
  end

  let(:processed_source) do
    RuboCop::Erb::RubyExtractor.call(
      RuboCop::ProcessedSource.new(template, 3.3, 'dummy.html.erb')
    ).first[:processed_source]
  end

  context 'when the block contains only HTML' do
    let(:template) do
      <<~ERB
        <%=
          render Label.new(
            title: 'Active',
          ) do
        %>Active<% end %>
      ERB
    end

    it 'leaves the template alone' do
      expect(report.errors).to be_empty
      expect(report.offenses).to be_empty
    end
  end

  context 'when Ruby code precedes end in the same tag' do
    let(:template) do
      <<~ERB
        <% items.each do
          display end %>
      ERB
    end

    it 'still reports the missing newline' do
      expect(report.offenses.map(&:line)).to eq([2])
    end
  end
end
