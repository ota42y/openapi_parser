class OpenAPIParser::SchemaValidator
  # 3.0: what the schemas for an object with allOf define together. JSON Schema
  # does not look at other schemas for `additionalProperties`, but 3.0 has no
  # unevaluatedProperties to close or type an object built with allOf. So
  # `additionalProperties` in an allOf member skips the properties in the scope.
  class AllOfScope
    # What one schema and its allOf, anyOf and oneOf members at every level
    # define. It only depends on the schema, so it is made once for each schema.
    class Definitions
      # @param [OpenAPIParser::Schemas::Schema] schema
      def initialize(schema)
        @names = {}
        @patterns = []
        @open = false
        @visited = {}.compare_by_identity
        collect(schema)
      end

      # @param [String] name
      # @return [Boolean]
      def include?(name)
        return true if @names.key?(name)

        @regexps ||= @patterns.uniq.map { |pattern| /#{pattern}/ }
        @regexps.any? { |regexp| name =~ regexp }
      end

      # @return [Boolean] whether a schema gives additionalProperties that is not false
      def open?
        @open
      end

      private

        # Schemas can refer to each other.
        def collect(schema)
          return if !schema.is_a?(OpenAPIParser::Schemas::Schema) || @visited.key?(schema)

          @visited[schema] = true
          if schema.is_a?(OpenAPIParser::Schemas::SchemaWithRef)
            collect(schema.ref_target)
            return collect(schema.ref_siblings)
          end

          schema.properties&.each_key { |name| @names[name] = true }
          @patterns.concat(schema.pattern_properties.keys) if schema.pattern_properties
          @open ||= ObjectValidator.additional_properties_allowed?(schema)
          # A schema can leave the discriminator property undefined.
          @names[schema.discriminator.property_name] = true if schema.discriminator
          [schema.all_of, schema.any_of, schema.one_of].each { |members| members&.each { |s| collect(s) } }
        end
    end

    # @param [Definitions] definitions of the outermost schema with allOf
    # @param [Array<String>] discriminator_names the properties of the discriminators that picked the schema
    def initialize(definitions, discriminator_names)
      @definitions = definitions
      @discriminator_names = discriminator_names
    end

    # @param [String] name
    # @return [Boolean] whether a schema for the object defines the property
    def defines?(name)
      @discriminator_names.include?(name) || @definitions.include?(name)
    end

    # @param [Array<String>] names the properties that `additionalProperties: false` in a member applies to
    # @return [Array<String>] the properties to reject. None when another schema
    #   allows them with an additionalProperties of its own.
    def undefined_names(names)
      return [] if @definitions.open?

      names.reject { |name| defines?(name) }
    end
  end
end
