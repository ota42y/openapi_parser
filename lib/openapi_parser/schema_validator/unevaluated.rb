require 'set'

class OpenAPIParser::SchemaValidator
  # 3.1: `unevaluatedProperties` and `unevaluatedItems`.
  module Unevaluated
    # The property names that the keywords evaluated, while a schema with
    # `unevaluatedProperties` (the owner) is checked for a value.
    # ObjectValidator adds what it covers.
    class Evaluated
      def initialize
        @properties = nil
      end

      # @param [String] name
      def add_property(name)
        (@properties ||= Set.new) << name
      end

      # @param [String] name
      def property?(name)
        !@properties.nil? && @properties.include?(name)
      end
    end
  end
end
