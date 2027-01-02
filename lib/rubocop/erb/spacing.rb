# frozen_string_literal: true

module RuboCop
  module Erb
    module Spacing
      def add_offense(
        range,
        ...
      )
        return if processed_source.is_a?(ERBSource) && range.source.strip.empty? &&
                  !processed_source.spacing_between_ruby_tokens?(range)

        super
      end
    end

    Cop::Layout::ExtraSpacing.prepend(Spacing)
    Cop::Layout::SpaceBeforeSemicolon.prepend(Spacing)
  end
end
