# frozen_string_literal: true

RSpec.describe RuboCop::Erb::DisableUncorrectable do
  subject(:report) do
    RuboCop::Cop::Commissioner.new([cop]).investigate(processed_source)
  end

  let(:cop) do
    cop_class.new(RuboCop::ConfigLoader.default_configuration, autocorrect: true, disable_uncorrectable: true)
  end

  let(:erb_source) do
    RuboCop::Erb::RubyExtractor.call(
      RuboCop::ProcessedSource.new(source_before, 3.1, 'dummy.html.erb')
    ).first[:processed_source]
  end

  let(:rewritten) do
    corrector = RuboCop::Cop::Corrector.new(RuboCop::ProcessedSource.new(source_before, 3.1))
    report.correctors.compact.each { |other| corrector.import!(other) }
    corrector.rewrite
  end

  context 'with an uncorrectable offense in a single-line tag' do
    let(:cop_class) do
      RuboCop::Cop::Style::UnlessElse
    end

    let(:processed_source) do
      erb_source
    end

    let(:source_before) do
      <<~ERB
        <% unless b %>
        1
        <% else %>
        2
        <% end %>
      ERB
    end

    let(:source_after) do
      source_before
    end

    it 'reports the offense without inserting a comment' do
      expect(report.offenses.map(&:status)).to eq([:unsupported])
      expect(rewritten).to eq(source_after)
    end
  end

  context 'with two uncorrectable offenses on the same line' do
    let(:cop_class) do
      RuboCop::Cop::Naming::MethodName
    end

    let(:processed_source) do
      erb_source
    end

    let(:source_before) do
      <<~ERB
        <% def fooBar; end; def barBaz; end %>
      ERB
    end

    let(:source_after) do
      source_before
    end

    it 'reports both of them as uncorrected' do
      expect(report.offenses.map(&:status)).to eq(%i[unsupported unsupported])
      expect(rewritten).to eq(source_after)
    end
  end

  context 'with an uncorrectable offense on a line that ends inside a tag' do
    let(:cop_class) do
      RuboCop::Cop::Naming::MethodName
    end

    let(:processed_source) do
      erb_source
    end

    let(:source_before) do
      <<~ERB
        <%
          def fooBar; end
        %>
      ERB
    end

    let(:source_after) do
      <<~ERB
        <%
          def fooBar; end # rubocop:todo Naming/MethodName
        %>
      ERB
    end

    it 'inserts a comment' do
      expect(report.offenses.map(&:status)).to eq([:corrected_with_todo])
      expect(rewritten).to eq(source_after)
    end
  end

  context 'with a correctable offense in ERB' do
    let(:cop_class) do
      RuboCop::Cop::Style::StringLiterals
    end

    let(:processed_source) do
      erb_source
    end

    let(:source_before) do
      <<~ERB
        <%= "a" %>
      ERB
    end

    let(:source_after) do
      <<~ERB
        <%= 'a' %>
      ERB
    end

    it 'still corrects the offense' do
      expect(report.offenses.map(&:status)).to eq([:corrected])
      expect(rewritten).to eq(source_after)
    end
  end

  context 'with an uncorrectable offense in Ruby' do
    let(:cop_class) do
      RuboCop::Cop::Naming::MethodName
    end

    let(:processed_source) do
      RuboCop::ProcessedSource.new(source_before, 3.1, 'dummy.rb')
    end

    let(:source_before) do
      <<~RUBY
        def fooBar; end
      RUBY
    end

    let(:source_after) do
      <<~RUBY
        def fooBar; end # rubocop:todo Naming/MethodName
      RUBY
    end

    it 'inserts a comment' do
      expect(report.offenses.map(&:status)).to eq([:corrected_with_todo])
      expect(rewritten).to eq(source_after)
    end
  end
end
