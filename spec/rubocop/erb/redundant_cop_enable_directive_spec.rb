# frozen_string_literal: true

RSpec.describe RuboCop::Erb::RedundantCopEnableDirective do
  subject(:offenses) do
    RuboCop::Cop::Commissioner.new([cop], [], raise_error: true).investigate(processed_source).offenses
  end

  let(:cop) do
    RuboCop::Cop::Lint::RedundantCopEnableDirective.new(RuboCop::ConfigLoader.default_configuration)
  end

  let(:filename) do
    'dummy.html.erb'
  end

  let(:processed_source) do
    RuboCop::Erb::RubyExtractor.call(
      RuboCop::ProcessedSource.new(source, 3.3, filename)
    ).first[:processed_source]
  end

  let(:messages) do
    offenses.map(&:message)
  end

  before do
    processed_source.config = RuboCop::ConfigLoader.default_configuration
    processed_source.registry = RuboCop::Cop::Registry.global
  end

  context 'with a redundant enable directive in an ERB comment' do
    let(:source) do
      <<~ERB
        <%# rubocop:enable Style/StringLiterals %>
        <%= "a" %>
      ERB
    end

    it 'reports the directive at the cop name' do
      expect(messages).to eq(['Lint/RedundantCopEnableDirective: Unnecessary enabling of Style/StringLiterals.'])
      expect(offenses.map { |offense| offense.location.begin_pos }).to eq([source.index('Style/StringLiterals')])
    end
  end

  context 'with an orphan pop directive in an ERB comment' do
    let(:source) do
      <<~ERB
        <%# rubocop:pop %>
        <%= "a" %>
      ERB
    end

    it 'reports the directive' do
      expect(messages).to eq(
        ['Lint/RedundantCopEnableDirective: Unnecessary `rubocop:pop` without a matching `rubocop:push`.']
      )
    end
  end

  context 'with an ERB comment that enables a cop twice' do
    let(:source) do
      <<~ERB
        <%# rubocop:disable Style/StringLiterals, Layout/LineLength %>
        <%= "a" %>
        <%# rubocop:enable Style/StringLiterals %>
        <%# rubocop:enable Layout/LineLength %>
        <%# rubocop:enable Layout/LineLength %>
      ERB
    end

    it 'reports only the second enable' do
      expect(messages).to eq(['Lint/RedundantCopEnableDirective: Unnecessary enabling of Layout/LineLength.'])
      expect(offenses.map { |offense| offense.location.line }).to eq([5])
    end
  end

  context 'with a matching disable and enable pair in ERB comments' do
    let(:source) do
      <<~ERB
        <%# rubocop:disable Style/StringLiterals %>
        <%= "a" %>
        <%# rubocop:enable Style/StringLiterals %>
      ERB
    end

    it 'does not report the enable' do
      expect(offenses).to be_empty
    end
  end

  context 'with a matching push and pop pair in ERB comments' do
    let(:source) do
      <<~ERB
        <%# rubocop:push -Style/StringLiterals %>
        <%= "a" %>
        <%# rubocop:pop %>
      ERB
    end

    it 'does not report the pop' do
      expect(offenses).to be_empty
    end
  end

  context 'with enable and pop only in the HTML text' do
    let(:source) do
      <<~ERB
        <p>enable pop</p>
        <%= "a" %>
      ERB
    end

    it 'does not report anything' do
      expect(offenses).to be_empty
    end
  end

  context 'with enable in the HTML text and a matching disable and enable pair' do
    let(:source) do
      <<~ERB
        <p>enable pop</p>
        <%# rubocop:disable Style/StringLiterals %>
        <%= "a" %>
        <%# rubocop:enable Style/StringLiterals %>
      ERB
    end

    it 'does not report the enable' do
      expect(offenses).to be_empty
    end
  end

  context 'with a redundant enable directive in a Ruby file' do
    let(:filename) do
      'dummy.rb'
    end

    let(:processed_source) do
      RuboCop::ProcessedSource.new(source, 3.3, filename)
    end

    let(:source) do
      <<~RUBY
        # rubocop:enable Style/StringLiterals
        a = "a"
      RUBY
    end

    it 'still reports the directive' do
      expect(messages).to eq(['Lint/RedundantCopEnableDirective: Unnecessary enabling of Style/StringLiterals.'])
    end
  end
end
