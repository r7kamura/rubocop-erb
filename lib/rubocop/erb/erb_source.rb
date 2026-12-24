# frozen_string_literal: true

module RuboCop
  module Erb
    class ERBSource < ProcessedSource
      attr_reader :herb_parse_result, :template_source

      def initialize(
        template_source,
        ...
      ) # rubocop:disable Layout/SpaceInsideParens
        # Parser's buffer converts CRLF to LF, so do the same to share its positions.
        @template_source = template_source.gsub("\r\n", "\n")
        @herb_parse_result = Herb.parse(@template_source)

        super(...)
      end

      # @param [Integer] byte_offset offset into the (original) source in bytes
      # @return [Integer] the equivalent character offset
      def byte_to_char_offset(byte_offset)
        template_source.byteslice(0, byte_offset).length
      end

      # @param [Integer] position full position in the buffer
      # @return [Herb::AST::Node, nil] the ERB node whose tag contains the position
      def erb_node_for_pos(position)
        erb_node_offsets.bsearch do |(range, _node)|
          next -1 if position < range.begin
          next 1 if position >= range.end

          0
        end&.last
      end

      # Buffer ranges of every ERB tag (`<% … %>`), paired with their node.
      #
      # @return [Array<(Range, Herb::AST::Node)>]
      def erb_node_offsets
        @erb_node_offsets ||= [].tap { |offsets| ERBNodeOffsetVisitor.new(self, offsets).visit(erb_root) }
      end

      # @return [Herb::AST::DocumentNode]
      def erb_root
        herb_parse_result.value
      end

      # Prefer {#herb_range_to_parser_range}: Herb ranges are always byte offsets,
      # while the unit of Herb position columns differs between herb versions
      # (e.g. bytes in 0.9.x and characters in 0.11.x for multi-byte Ruby code).
      #
      # @param [Herb::Location] location
      # @return [Parser::Source::Range]
      def herb_location_to_parser_range(location)
        Parser::Source::Range.new(buffer,
                                  herb_position_to_buffer_pos(location.start),
                                  herb_position_to_buffer_pos(location.end))
      end

      # @param [Herb::Position] position
      # @return [Integer]
      def herb_position_to_buffer_pos(position)
        line_range = buffer.line_range(position.line)
        # Herb reports columns as byte offsets, but the parser buffer uses
        # character offsets; convert so multi-byte characters line up.
        char_column = line_range.source.byteslice(0, position.column).length
        line_range.begin.begin_pos + char_column
      end

      # @param [Herb::Position] position
      # @return [Parser::Source::Range] zero-width range at the position
      def herb_position_to_parser_range(position)
        pos = herb_position_to_buffer_pos(position)
        Parser::Source::Range.new(buffer, pos, pos)
      end

      # @param [Herb::Range] range
      # @return [Parser::Source::Range]
      def herb_range_to_parser_range(range)
        # Herb ranges are byte offsets into the source; the parser buffer uses
        # character offsets, so convert to keep multi-byte characters aligned.
        Parser::Source::Range.new(buffer, byte_to_char_offset(range.from), byte_to_char_offset(range.to))
      end

      # Replay ordered replacements in reverse so offsets stay relative to the
      # original tag. Indentation changes outside tags need no delimiter check.
      def preserves_delimiters?(replacements)
        groups = replacements.group_by { |range, _| erb_tag_at(range) }
        groups.all? do |tag, edits|
          if tag
            preserves_tag?(*tag, edits)
          else
            edits.all? do |range, text|
              template_source[range.begin_pos...range.end_pos].strip.empty? && text.to_s.strip.empty?
            end
          end
        end
      end

      # @return [Boolean] whether the buffer range lies entirely within the Ruby
      #   content (between the delimiters) of a single ERB tag
      def range_within_ruby_content?(
        begin_pos,
        end_pos
      )
        return false unless (node = erb_node_for_pos(begin_pos)) && (content = node.content)

        content_range = herb_range_to_parser_range(content.range)
        begin_pos >= content_range.begin_pos && end_pos <= content_range.end_pos
      end

      # @param [Array<Parser::Source::Range>] ranges in the order of position
      # @return [Range] positions of the ranges, extended to cover whole tags
      def tag_positions(ranges)
        first = erb_tag_at(ranges.first)&.first || ranges.first
        last = erb_tag_at(ranges.last)&.last || ranges.last
        first.begin_pos..last.end_pos
      end

      # Convert various Herb node or range types to a Parser::Source::Range
      # Unrecognized values are passed through
      #
      # @param [#range, #location, Herb::Location, Herb::Range, Object] node_or_range
      # @return [Parser::Source::Range, Object, nil]
      def to_range(node_or_range)
        node_or_range = node_or_range.range if node_or_range.respond_to?(:range)
        node_or_range = herb_node_range(node_or_range) || node_or_range.location if node_or_range.is_a?(Herb::AST::Node)
        node_or_range = node_or_range.location if node_or_range.is_a?(Herb::Token)
        node_or_range = herb_location_to_parser_range(node_or_range) if node_or_range.is_a?(Herb::Location)
        node_or_range = herb_range_to_parser_range(node_or_range) if node_or_range.is_a?(Herb::Range)
        node_or_range = herb_position_to_parser_range(node_or_range) if node_or_range.is_a?(Herb::Position)

        node_or_range
      end

      private

      def delimiters(text)
        Herb.lex(text).value.select { |token| %w[TOKEN_ERB_START TOKEN_ERB_END].include?(token.type) }
      end

      def erb_tag_at(range)
        tag = erb_tags.bsearch { |_, closing| closing.end_pos > range.begin_pos }
        tag if tag && tag.first.end_pos <= range.begin_pos
      end

      # A single tag can span several Herb AST nodes. Index its lexical
      # boundaries once, in the character coordinates used by RuboCop.
      def erb_tags
        @erb_tags ||= delimiters(template_source).each_cons(2).filter_map do |opening, closing|
          next unless opening.type == 'TOKEN_ERB_START' && closing.type == 'TOKEN_ERB_END'

          [herb_range_to_parser_range(opening.range), herb_range_to_parser_range(closing.range)]
        end
      end

      # Herb AST nodes have no byte range of their own, so derive one from the
      # tokens of an ERB node when possible.
      #
      # @param [Herb::AST::Node] node
      # @return [Herb::Range, nil]
      def herb_node_range(node)
        return unless node.respond_to?(:tag_opening) && node.respond_to?(:tag_closing)
        return unless node.tag_opening && node.tag_closing

        Herb::Range.new(node.tag_opening.range.from, node.tag_closing.range.to)
      end

      def preserves_tag?(
        opening,
        closing,
        edits
      )
        start = opening.begin_pos
        tag = template_source[start...closing.end_pos]
        edits.reverse_each do |range, replacement|
          tag[(range.begin_pos - start)...(range.end_pos - start)] = replacement.to_s
        end

        tokens = delimiters(tag)
        tokens.size == 2 &&
          tokens.first.type == 'TOKEN_ERB_START' && tokens.first.range.from.zero? &&
          tokens.first.value == template_source[start...opening.end_pos] &&
          tokens.last.type == 'TOKEN_ERB_END' && tokens.last.range.to == tag.bytesize &&
          tokens.last.value == template_source[closing.begin_pos...closing.end_pos]
      end

      # Collects the buffer range of every ERB tag, paired with its node.
      class ERBNodeOffsetVisitor < Herb::Visitor
        def initialize(
          source,
          offsets
        )
          @source = source
          @offsets = offsets
          super()
        end

        # Herb splits a tag like `<% case … when … %>` into several nodes, each of
        # which lacks the opening or closing delimiter, or even all tokens.
        def visit_erb_node(node)
          tokens = [node.tag_opening, node.content, node.tag_closing].compact
          if tokens.any?
            @offsets << [
              Range.new(@source.byte_to_char_offset(tokens.first.range.from),
                        @source.byte_to_char_offset(tokens.last.range.to),
                        true),
              node
            ]
          end
          super
        end
      end
      private_constant :ERBNodeOffsetVisitor
    end
  end
end
