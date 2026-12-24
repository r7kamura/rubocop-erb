# frozen_string_literal: true

module RuboCop
  module Erb
    # Skip a correction that forms an ERB delimiter together with the previous ones
    # of the same cop. Since the others change the template, RuboCop inspects it
    # again and reports the skipped offense based on the new template.
    module SkipConflictingCorrection
      private

      def apply_correction(corrector)
        super unless corrector && current_corrector&.forms_delimiter_with?(corrector)
      end
    end
    Cop::Base.prepend(SkipConflictingCorrection)
  end
end
