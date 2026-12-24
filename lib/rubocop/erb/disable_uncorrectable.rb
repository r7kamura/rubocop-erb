# frozen_string_literal: true

module RuboCop
  module Erb
    # `--disable-uncorrectable` inserts `# rubocop:todo` comments as Ruby code,
    # usually at the end of the line. Outside of an ERB tag they would be rendered
    # as text and never disable the cop, so leave such offenses uncorrected.
    module DisableUncorrectable
      private

      def attempt_correction(
        range,
        corrector
      )
        return :unsupported if !corrector && disable_uncorrectable? && !todo_comment_insertable?(range)

        super
      end

      def todo_comment_insertable?(range)
        return true unless processed_source.is_a?(ERBSource)

        processed_source.preserves_delimiters?(disable_offense(range).as_replacements)
      end
    end
    Cop::Base.prepend(DisableUncorrectable)
  end
end
