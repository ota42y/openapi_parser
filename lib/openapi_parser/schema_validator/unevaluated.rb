class OpenAPIParser::SchemaValidator
  # 3.1: `unevaluatedProperties` and `unevaluatedItems`.
  module Unevaluated
    # The property names and item offsets that the keywords evaluated, while a
    # schema with `unevaluatedProperties` or `unevaluatedItems` (the owner) is
    # checked for a value. ObjectValidator and ArrayValidator add what they
    # cover. A check that can fail without failing the whole value, like an
    # `anyOf` member, adds to an Evaluated of its own, which is merged only when
    # it passes (SchemaValidator#validate_trial).
    # Other checks for the same value, like allOf members, `$ref`, `then`,
    # `else`, `dependentSchemas` and the schema a discriminator picks, add
    # directly: when they fail, the value fails up to such a check or the
    # owner, and their additions are dropped with it.
    # The Hashes are made only when something is added.
    class Evaluated
      EMPTY = {}.freeze

      def initialize
        @properties = nil
        @items = nil
        @all_properties = false
        @all_items = false
      end

      # @param [String] name
      def add_property(name)
        (@properties ||= {})[name] = true
      end

      # @param [Integer] index
      def add_item(index)
        (@items ||= {})[index] = true
      end

      def add_all_properties
        @all_properties = true
      end

      def add_all_items
        @all_items = true
      end

      # @param [String] name
      def property?(name)
        @all_properties || (!@properties.nil? && @properties.key?(name))
      end

      # @param [Integer] index
      def item?(index)
        @all_items || (!@items.nil? && @items.key?(index))
      end

      def properties
        @properties || EMPTY
      end

      def items
        @items || EMPTY
      end

      def all_properties?
        @all_properties
      end

      def all_items?
        @all_items
      end

      # @param [Evaluated] other
      def merge!(other)
        (@properties ||= {}).merge!(other.properties) unless other.properties.empty?
        (@items ||= {}).merge!(other.items) unless other.items.empty?
        @all_properties ||= other.all_properties?
        @all_items ||= other.all_items?
        self
      end
    end
  end
end
