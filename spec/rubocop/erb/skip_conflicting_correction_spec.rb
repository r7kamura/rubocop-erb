# frozen_string_literal: true

RSpec.describe RuboCop::Erb::SkipConflictingCorrection do
  subject(:report) do
    RuboCop::Cop::Commissioner.new([cop]).investigate(processed_source)
  end

  let(:cop) do
    cop_class.new(RuboCop::Config.new, autocorrect: true)
  end

  let(:cop_class) do
    stub_const(
      'RuboCop::Cop::Style::NoXY',
      Class.new(RuboCop::Cop::Base) do
        extend RuboCop::Cop::AutoCorrector

        def on_str(node)
          node.source.enum_for(:scan, /[xy]/).each do
            offset = Regexp.last_match.begin(0)
            range = node.source_range.adjust(begin_pos: offset).resize(1)
            add_offense(range, message: 'Remove it.') { |corrector| corrector.remove(range) }
          end
        end
      end
    )
  end

  let(:processed_source) do
    RuboCop::Erb::RubyExtractor.call(
      RuboCop::ProcessedSource.new(source_before, 3.1, 'dummy.html.erb')
    ).first[:processed_source]
  end

  let(:rewritten) do
    corrector = RuboCop::Cop::Corrector.new(RuboCop::ProcessedSource.new(source_before, 3.1))
    report.correctors.compact.each { |other| corrector.import!(other) }
    corrector.rewrite
  end

  context 'when corrections of one cop form a delimiter together' do
    let(:source_before) do
      <<~ERB
        <%= "%xy>" %>
        <%= "axb" %>
      ERB
    end

    let(:source_after) do
      <<~ERB
        <%= "%y>" %>
        <%= "ab" %>
      ERB
    end

    it 'skips only the conflicting correction' do
      expect(rewritten).to eq(source_after)
    end
  end

  context 'when the skipped correction is inspected again' do
    let(:source_before) do
      <<~ERB
        <%= "%y>" %>
      ERB
    end

    it 'reports the offense as uncorrected' do
      expect(report.offenses.map(&:status)).to eq([:unsupported])
      expect(rewritten).to eq(source_before)
    end
  end
end
