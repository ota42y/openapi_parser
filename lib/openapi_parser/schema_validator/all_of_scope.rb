class OpenAPIParser::SchemaValidator
  # 3.0: what the schemas for an object with allOf define together. JSON Schema
  # does not look at other schemas for `additionalProperties`, but 3.0 has no
  # unevaluatedProperties to close or type an object built with allOf. So
  # `additionalProperties` in an allOf member skips the properties in the scope.
  class AllOfScope
    # What one schema and its allOf, anyOf and oneOf members at every level
    # define. It only depends on the schema, so it is made once for each schema.
    class Definitions
      # @return [Array<OpenAPIParser::Schemas::Discriminator>] the discriminators that pick an allOf child (before 3.0.4)
      attr_reader :child_discriminators

      # @param [OpenAPIParser::Schemas::Schema] schema
      def initialize(schema)
        @names = {}
        @patterns = []
        @child_discriminators = []
        @open = false
        @visited = {}.compare_by_identity
        # The schemas that always apply go first, because a schema is only
        # collected once, and only their discriminators are sure to be used.
        @later = []
        collect(schema, always_applies: true)
        collect(@later.shift, always_applies: false) until @later.empty?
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

        # @param [Boolean] always_applies false for anyOf and oneOf members
        def collect(schema, always_applies:)
          return if !schema.is_a?(OpenAPIParser::Schemas::Schema) || @visited.key?(schema)

          @visited[schema] = true
          if schema.is_a?(OpenAPIParser::Schemas::SchemaWithRef)
            collect(schema.ref_target, always_applies: always_applies)
            return collect(schema.ref_siblings, always_applies: always_applies)
          end

          schema.properties&.each_key { |name| @names[name] = true }
          @patterns.concat(schema.pattern_properties.keys) if schema.pattern_properties
          @open ||= ObjectValidator.additional_properties_allowed?(schema)
          # A schema can leave the discriminator property undefined.
          @names[schema.discriminator.property_name] = true if schema.discriminator
          @child_discriminators << schema.discriminator if always_applies && picks_child?(schema)

          schema.all_of&.each { |s| collect(s, always_applies: always_applies) }
          @later.concat(schema.any_of || []).concat(schema.one_of || [])
        end

        # Next to allOf, anyOf or oneOf, a discriminator does not pick a child.
        def picks_child?(schema)
          return false if !schema.discriminator || schema.all_of || schema.any_of || schema.one_of

          schema.root.use_legacy_all_of_discriminator?
        end
    end

    # @param [Definitions] definitions of the outermost schema with allOf
    # @param [Array<String>] discriminator_names the properties of the discriminators that picked the schema
    # @yield finds the children that the discriminators in the definitions pick
    # @yieldreturn [Array<Definitions>]
    def initialize(definitions, discriminator_names, &find_children)
      @definitions = definitions
      @discriminator_names = discriminator_names
      @find_children = find_children
    end

    # @param [String] name
    # @return [Boolean] whether a schema for the object defines the property
    def defines?(name)
      defined_without_children?(name) || children.any? { |child| child.include?(name) }
    end

    # @param [Array<String>] names the properties that `additionalProperties: false` in a member applies to
    # @return [Array<String>] the properties to reject. None when another schema
    #   allows them with an additionalProperties of its own.
    def undefined_names(names)
      return [] if @definitions.open?

      names = names.reject { |name| defined_without_children?(name) }
      return [] if names.empty? || children.any?(&:open?)

      names.reject { |name| defines?(name) }
    end

    private

      def defined_without_children?(name)
        @discriminator_names.include?(name) || @definitions.include?(name)
      end

      # Only found when they are needed, because a child can be in another file.
      # @return [Array<Definitions>]
      def children
        @children ||= @find_children.call
      end
  end
end
