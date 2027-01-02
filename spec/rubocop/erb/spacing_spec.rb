# frozen_string_literal: true

RSpec.describe RuboCop::Erb::Spacing do
  subject(:report) do
    RuboCop::Cop::Commissioner.new(cops).investigate(processed_source)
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
    RuboCop::Erb::RubyExtractor.call(source).first[:processed_source]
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
end
