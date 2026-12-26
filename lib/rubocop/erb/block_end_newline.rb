# frozen_string_literal: true

module RuboCop
  module Erb
    module BlockEndNewline
      def on_block(node)
        return if processed_source.is_a?(ERBSource) && !node.body && !node.arguments.source_range

        super
      end
    end
    Cop::Layout::BlockEndNewline.prepend(BlockEndNewline)
  end
end
