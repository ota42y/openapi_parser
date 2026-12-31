require_relative '../../spec_helper'

RSpec.describe 'unevaluatedProperties and unevaluatedItems keywords' do
  let(:options) { ::OpenAPIParser::SchemaValidator::Options.new }
  let(:openapi_version) { '3.1.0' }
  let(:root) do
    raw = {
      'openapi' => openapi_version,
      'info' => { 'title' => 'test', 'version' => '1.0' },
      'paths' => {},
      'components' => { 'schemas' => schemas },
    }
    OpenAPIParser.parse(raw, strict_reference_validation: true)
  end
  let(:schema) { root.components.schemas['Target'] }

  def validate(value, validate_options = options)
    OpenAPIParser::SchemaValidator.validate(value, schema, validate_options)
  end

  describe 'unevaluatedProperties' do
    context 'when false closes an object built with allOf' do
      let(:schemas) do
        {
          'Target' => {
            'allOf' => [{ 'properties' => { 'name' => { 'type' => 'string' } } }],
            'properties' => { 'age' => { 'type' => 'integer' } },
            'unevaluatedProperties' => false,
          },
        }
      end

      it 'accepts the properties from allOf and next to it' do
        value = { 'name' => 'Ann', 'age' => 3 }
        expect(validate(value)).to eq value
      end

      it 'rejects a property that no keyword evaluated' do
        expect { validate({ 'name' => 'Ann', 'age' => 3, 'extra' => 1 }) }.to raise_error(
          OpenAPIParser::NotExistPropertyDefinition,
          %r{#/components/schemas/Target does not define properties: extra},
        )
      end
    end

    context 'when the properties come from a $ref' do
      let(:schemas) do
        {
          'Base' => { 'properties' => { 'name' => { 'type' => 'string' } } },
          'Target' => {
            '$ref' => '#/components/schemas/Base',
            'properties' => { 'age' => { 'type' => 'integer' } },
            'unevaluatedProperties' => false,
          },
        }
      end

      it 'counts the properties of the referenced schema' do
        value = { 'name' => 'Ann', 'age' => 3 }
        expect(validate(value)).to eq value
      end

      it 'counts the properties next to the $ref' do
        expect { validate({ 'age' => 3, 'extra' => 1 }) }.to raise_error(
          OpenAPIParser::NotExistPropertyDefinition,
          /does not define properties: extra$/,
        )
      end
    end

    context 'when it is a schema' do
      let(:schemas) do
        {
          'Target' => {
            'properties' => { 'name' => { 'type' => 'string' } },
            'unevaluatedProperties' => { 'type' => 'integer' },
          },
        }
      end

      it 'checks the other properties with the schema' do
        expect { validate({ 'name' => 'Ann', 'age' => 'three' }) }.to raise_error(
          OpenAPIParser::ValidateError,
          %r{#/components/schemas/Target/unevaluatedProperties expected integer, but received String: "three"},
        )
      end

      it 'does not check the evaluated properties with the schema' do
        value = { 'name' => 'Ann', 'age' => 3 }
        expect(validate(value)).to eq value
      end
    end

    context 'when it is true' do
      let(:schemas) do
        {
          'Target' => {
            'properties' => { 'name' => { 'type' => 'string' } },
            'unevaluatedProperties' => true,
          },
        }
      end

      it 'accepts any other property' do
        value = { 'name' => 'Ann', 'age' => 3 }
        expect(validate(value)).to eq value
      end
    end

    context 'when anyOf is used' do
      let(:schemas) do
        {
          'Target' => {
            'anyOf' => [
              { 'properties' => { 'name' => { 'type' => 'string' } } },
              { 'properties' => { 'age' => { 'type' => 'integer' } } },
              { 'properties' => { 'email' => { 'type' => 'string' } }, 'required' => ['phone'] },
            ],
            'unevaluatedProperties' => false,
          },
        }
      end

      it 'counts the properties of every member that passes' do
        value = { 'name' => 'Ann', 'age' => 3 }
        expect(validate(value)).to eq value
      end

      it 'does not count the properties of a member that fails' do
        expect { validate({ 'name' => 'Ann', 'email' => 'ann@example.com' }) }.to raise_error(
          OpenAPIParser::NotExistPropertyDefinition,
          /does not define properties: email$/,
        )
      end
    end

    context 'when oneOf is used' do
      let(:schemas) do
        {
          'Target' => {
            'oneOf' => [
              { 'properties' => { 'name' => { 'type' => 'string' } }, 'required' => ['name'] },
              { 'properties' => { 'age' => { 'type' => 'integer' } }, 'required' => ['age'] },
            ],
            'unevaluatedProperties' => false,
          },
        }
      end

      it 'counts the properties of the member that passes' do
        value = { 'name' => 'Ann' }
        expect(validate(value)).to eq value
      end
    end

    context 'when if, then and else are used' do
      let(:schemas) do
        {
          'Target' => {
            'if' => { 'properties' => { 'kind' => { 'const' => 'card' } }, 'required' => ['kind'] },
            'then' => { 'properties' => { 'card_number' => { 'type' => 'string' } } },
            'else' => { 'properties' => { 'account_number' => { 'type' => 'string' } } },
            'unevaluatedProperties' => false,
          },
        }
      end

      it 'counts the properties of if and then when if passes' do
        value = { 'kind' => 'card', 'card_number' => '1' }
        expect(validate(value)).to eq value
      end

      it 'counts the properties of else, but not of if, when if fails' do
        expect { validate({ 'kind' => 'bank', 'account_number' => '1' }) }.to raise_error(
          OpenAPIParser::NotExistPropertyDefinition,
          /does not define properties: kind$/,
        )
      end
    end

    context 'when dependentSchemas is used' do
      let(:schemas) do
        {
          'Target' => {
            'properties' => { 'name' => { 'type' => 'string' } },
            'dependentSchemas' => {
              'card_number' => { 'properties' => { 'card_number' => { 'type' => 'string' }, 'expiry' => { 'type' => 'string' } } },
            },
            'unevaluatedProperties' => false,
          },
        }
      end

      it 'counts the properties of the schema for a property in the object' do
        value = { 'name' => 'Ann', 'card_number' => '1', 'expiry' => '12/30' }
        expect(validate(value)).to eq value
      end

      it 'does not count the properties of the schema for a property not in the object' do
        expect { validate({ 'name' => 'Ann', 'expiry' => '12/30' }) }.to raise_error(
          OpenAPIParser::NotExistPropertyDefinition,
          /does not define properties: expiry$/,
        )
      end
    end

    context 'when patternProperties is used' do
      let(:schemas) do
        {
          'Target' => {
            'allOf' => [{ 'patternProperties' => { '^x-' => { 'type' => 'string' } } }],
            'unevaluatedProperties' => false,
          },
        }
      end

      it 'counts the properties that match patternProperties' do
        value = { 'x-note' => 'hi' }
        expect(validate(value)).to eq value
      end
    end

    context 'when additionalProperties is a schema' do
      let(:schemas) do
        {
          'Target' => {
            'properties' => { 'name' => { 'type' => 'string' } },
            'additionalProperties' => { 'type' => 'integer' },
            'unevaluatedProperties' => false,
          },
        }
      end

      it 'counts every property with additionalProperties' do
        value = { 'name' => 'Ann', 'age' => 3 }
        expect(validate(value)).to eq value
      end
    end

    context 'when additionalProperties is a schema in an allOf member' do
      let(:schemas) do
        {
          'Target' => {
            'allOf' => [{ 'properties' => { 'name' => { 'type' => 'string' } }, 'additionalProperties' => additional_properties }],
            'unevaluatedProperties' => false,
          },
        }
      end
      let(:additional_properties) { { 'type' => 'integer' } }

      it 'counts every property' do
        value = { 'name' => 'Ann', 'age' => 3 }
        expect(validate(value)).to eq value
      end

      context 'when the schema is empty' do
        let(:additional_properties) { {} }

        it 'counts every property, as with true' do
          value = { 'name' => 'Ann', 'age' => 3 }
          expect(validate(value)).to eq value
        end
      end

      context 'when it is false instead' do
        let(:additional_properties) { false }

        it 'does not count the other properties' do
          expect { validate({ 'name' => 'Ann', 'age' => 3 }) }.to raise_error(OpenAPIParser::NotExistPropertyDefinition)
        end
      end
    end

    context 'when additionalProperties is true' do
      let(:schemas) do
        {
          'Target' => {
            'allOf' => [{ 'properties' => { 'name' => { 'type' => 'string' } }, 'additionalProperties' => true }],
            'unevaluatedProperties' => false,
          },
        }
      end

      it 'counts every property, unlike when additionalProperties is not given' do
        value = { 'name' => 'Ann', 'age' => 3 }
        expect(validate(value)).to eq value
      end
    end

    context 'when the object is nested' do
      let(:schemas) do
        {
          'Target' => {
            'properties' => {
              'open' => { 'properties' => { 'name' => { 'type' => 'string' } } },
              'closed' => { 'properties' => { 'name' => { 'type' => 'string' } }, 'unevaluatedProperties' => false },
            },
            'unevaluatedProperties' => false,
          },
        }
      end

      it 'does not check the properties of the nested object' do
        value = { 'open' => { 'name' => 'Ann', 'age' => 3 } }
        expect(validate(value)).to eq value
      end

      it 'checks the nested object with its own unevaluatedProperties' do
        expect { validate({ 'closed' => { 'name' => 'Ann', 'age' => 3 } }) }.to raise_error(
          OpenAPIParser::NotExistPropertyDefinition,
          %r{#/components/schemas/Target/properties/closed does not define properties: age},
        )
      end
    end

    context 'when a cousin has unevaluatedProperties' do
      let(:schemas) do
        {
          'Target' => {
            'allOf' => [
              { 'properties' => { 'name' => { 'type' => 'string' } } },
              { 'unevaluatedProperties' => false },
            ],
          },
        }
      end

      it 'does not count the properties evaluated by the other allOf members' do
        expect { validate({ 'name' => 'Ann' }) }.to raise_error(
          OpenAPIParser::NotExistPropertyDefinition,
          %r{#/components/schemas/Target/allOf/1 does not define properties: name},
        )
      end
    end

    context 'when an inner schema has unevaluatedProperties' do
      let(:schemas) do
        {
          'Target' => {
            'allOf' => [
              {
                'properties' => { 'name' => { 'type' => 'string' } },
                'unevaluatedProperties' => { 'type' => 'integer' },
              },
            ],
            'unevaluatedProperties' => false,
          },
        }
      end

      it 'counts every property for the outer one' do
        value = { 'name' => 'Ann', 'age' => 3 }
        expect(validate(value)).to eq value
      end
    end

    context 'when not is used' do
      let(:schemas) do
        {
          'Target' => {
            'properties' => { 'name' => { 'type' => 'string' } },
            'not' => { 'properties' => { 'age' => { 'type' => 'string' } }, 'required' => ['age'] },
            'unevaluatedProperties' => false,
          },
        }
      end

      it 'does not count the properties in not' do
        expect { validate({ 'name' => 'Ann', 'age' => 3 }) }.to raise_error(
          OpenAPIParser::NotExistPropertyDefinition,
          /does not define properties: age$/,
        )
      end
    end

    context 'when a check for the same value fails inside an anyOf member that passes' do
      let(:schemas) do
        {
          'Target' => {
            'properties' => { 'name' => { 'type' => 'string' } },
            'anyOf' => [
              {
                'anyOf' => [
                  { 'allOf' => [{ 'properties' => { 'age' => { 'type' => 'integer' } } }, { 'required' => ['email'] }] },
                  { 'required' => ['name'] },
                ],
              },
            ],
            'unevaluatedProperties' => false,
          },
        }
      end

      it 'does not count the properties of the failed check' do
        expect { validate({ 'name' => 'Ann', 'age' => 3 }) }.to raise_error(
          OpenAPIParser::NotExistPropertyDefinition,
          /does not define properties: age$/,
        )
      end
    end

    context 'when the schema is recursive' do
      let(:schemas) do
        {
          'Target' => {
            'anyOf' => [
              { 'properties' => { 'left' => { 'type' => 'integer' } }, 'required' => ['left'] },
              { 'properties' => { 'right' => { 'type' => 'integer' } }, 'required' => ['right'] },
            ],
            'properties' => { 'child' => { '$ref' => '#/components/schemas/Target' } },
            'unevaluatedProperties' => false,
          },
        }
      end

      it 'does not count the properties of the child object for the parent' do
        expect { validate({ 'left' => 1, 'extra' => 1, 'child' => { 'right' => 2 } }) }.to raise_error(
          OpenAPIParser::NotExistPropertyDefinition,
          /does not define properties: extra$/,
        )
      end
    end

    context 'when coerce_value is enabled' do
      let(:options) { ::OpenAPIParser::SchemaValidator::Options.new(coerce_value: true) }
      let(:schemas) do
        {
          'Target' => {
            'anyOf' => [
              { 'properties' => { 'age' => { 'type' => 'integer' } } },
              { 'properties' => { 'age' => {}, 'size' => { 'type' => 'integer' } } },
            ],
            'unevaluatedProperties' => { 'type' => 'integer' },
          },
        }
      end

      it 'coerces the other properties with the schema' do
        expect(validate({ 'count' => '3' })).to eq({ 'count' => 3 })
      end
      it 'keeps the value coerced by the first anyOf member that passes' do
        expect(validate({ 'age' => '3' })).to eq({ 'age' => 3 })
      end

      it 'counts a later anyOf member that passes without changing the value' do
        expect(validate({ 'age' => '3', 'size' => '4' })).to eq({ 'age' => 3, 'size' => '4' })
      end

      context 'when a later anyOf member accepts only the original value' do
        let(:schemas) do
          {
            'Target' => {
              'anyOf' => [
                { 'properties' => { 'age' => { 'type' => 'integer' } } },
                { 'properties' => { 'age' => { 'type' => 'string' }, 'size' => { 'type' => 'string' } } },
              ],
              'unevaluatedProperties' => false,
            },
          }
        end

        it 'checks the later member with the original value' do
          expect(validate({ 'age' => '3', 'size' => 'L' })).to eq({ 'age' => 3, 'size' => 'L' })
        end
      end

      context 'when one oneOf member accepts the value without coercion' do
        let(:schemas) do
          {
            'Target' => {
              'oneOf' => [
                { 'properties' => { 'age' => { 'type' => 'integer' } }, 'required' => ['age'] },
                { 'properties' => { 'size' => { 'type' => 'string' } }, 'required' => ['size'] },
              ],
              'unevaluatedProperties' => false,
            },
          }
        end

        it 'counts the properties of that member' do
          expect(validate({ 'age' => 3 })).to eq({ 'age' => 3 })
        end

        it 'rejects a property that the member does not evaluate' do
          expect { validate({ 'age' => 3, 'x' => 1 }) }.to raise_error(OpenAPIParser::NotExistPropertyDefinition)
        end
      end
    end

    context 'with a 3.0 document' do
      let(:openapi_version) { '3.0.3' }
      let(:schemas) do
        {
          'Target' => {
            'allOf' => [{ 'properties' => { 'name' => { 'type' => 'string' } } }],
            'unevaluatedProperties' => false,
          },
        }
      end

      it 'checks the keyword in the same way' do
        expect { validate({ 'name' => 'Ann', 'extra' => 1 }) }.to raise_error(
          OpenAPIParser::NotExistPropertyDefinition,
          /does not define properties: extra$/,
        )
      end
    end

    context 'with the discriminator of a 3.0 document' do
      let(:openapi_version) { '3.0.3' }
      let(:schemas) do
        {
          'Pet' => {
            'type' => 'object',
            'required' => ['petType'],
            'discriminator' => { 'propertyName' => 'petType' },
            'properties' => { 'petType' => { 'type' => 'string' }, 'name' => { 'type' => 'string' } },
          },
          'Cat' => {
            'allOf' => [
              { '$ref' => '#/components/schemas/Pet' },
              { 'type' => 'object', 'properties' => { 'meow' => { 'type' => 'boolean' } } },
            ],
          },
          'Dog' => {
            'allOf' => [
              { '$ref' => '#/components/schemas/Pet' },
              { 'type' => 'object', 'properties' => { 'bark' => { 'type' => 'boolean' } } },
            ],
          },
          'Target' => {
            'oneOf' => [{ '$ref' => '#/components/schemas/Cat' }, { '$ref' => '#/components/schemas/Dog' }],
            'discriminator' => { 'propertyName' => 'petType' },
            'unevaluatedProperties' => false,
          },
        }
      end

      it 'counts the properties of the mapped schema' do
        value = { 'petType' => 'Cat', 'name' => 'Tama', 'meow' => true }
        expect(validate(value)).to eq value
      end
    end
  end

  describe 'unevaluatedItems' do
    context 'when false closes an array with prefixItems' do
      let(:schemas) do
        {
          'Target' => {
            'prefixItems' => [{ 'type' => 'string' }, { 'type' => 'integer' }],
            'unevaluatedItems' => false,
          },
        }
      end

      it 'accepts the items covered by prefixItems' do
        value = ['Ann', 3]
        expect(validate(value)).to eq value
      end

      it 'rejects an item after them' do
        expect { validate(['Ann', 3, true]) }.to raise_error(
          OpenAPIParser::FalseSchemaError,
          %r{#/components/schemas/Target/unevaluatedItems},
        )
      end
    end

    context 'when items is given' do
      let(:schemas) do
        {
          'Target' => {
            'allOf' => [{ 'prefixItems' => [{ 'type' => 'string' }], 'items' => { 'type' => 'integer' } }],
            'unevaluatedItems' => false,
          },
        }
      end

      it 'counts every item' do
        value = ['Ann', 3, 4]
        expect(validate(value)).to eq value
      end
    end

    context 'when it is a schema' do
      let(:schemas) do
        {
          'Target' => {
            'prefixItems' => [{ 'type' => 'string' }],
            'unevaluatedItems' => { 'type' => 'integer' },
          },
        }
      end

      it 'checks the other items with the schema' do
        expect { validate(['Ann', 'three']) }.to raise_error(
          OpenAPIParser::ValidateError,
          %r{#/components/schemas/Target/unevaluatedItems expected integer, but received String: "three"},
        )
      end
    end

    context 'when contains is used' do
      let(:schemas) do
        {
          'Target' => {
            'contains' => { 'type' => 'string' },
            'unevaluatedItems' => { 'type' => 'integer' },
          },
        }
      end

      it 'counts the items that match contains' do
        value = ['Ann', 3, 'Bob']
        expect(validate(value)).to eq value
      end
    end

    context 'when anyOf is used' do
      let(:schemas) do
        {
          'Target' => {
            'anyOf' => [
              { 'prefixItems' => [{ 'type' => 'string' }] },
              { 'prefixItems' => [{ 'type' => 'string' }], 'items' => { 'type' => 'boolean' } },
            ],
            'unevaluatedItems' => { 'type' => 'integer' },
          },
        }
      end

      it 'counts the items of every member that passes' do
        value = ['Ann', true]
        expect(validate(value)).to eq value
      end

      it 'does not count the items of a member that fails' do
        expect { validate(['Ann', 'Bob']) }.to raise_error(
          OpenAPIParser::ValidateError,
          /unevaluatedItems expected integer, but received String: "Bob"/,
        )
      end
    end

    context 'when the array is nested' do
      let(:schemas) do
        {
          'Target' => {
            'prefixItems' => [{ 'type' => 'array', 'items' => { 'type' => 'integer' } }],
            'unevaluatedItems' => false,
          },
        }
      end

      it 'does not check the items of the nested array' do
        value = [[1, 2]]
        expect(validate(value)).to eq value
      end

      it 'does not count the items of the nested array for the outer one' do
        expect { validate([[1, 2], 3]) }.to raise_error(
          OpenAPIParser::FalseSchemaError,
          %r{#/components/schemas/Target/unevaluatedItems},
        )
      end

      context 'when the nested array matches contains' do
        let(:schemas) do
          {
            'Target' => {
              'contains' => { 'type' => 'array', 'items' => { 'type' => 'integer' } },
              'unevaluatedItems' => false,
            },
          }
        end

        it 'does not count the items of the nested array for the outer one' do
          expect { validate([[1, 2], 3]) }.to raise_error(
            OpenAPIParser::FalseSchemaError,
            %r{#/components/schemas/Target/unevaluatedItems},
          )
        end
      end
    end

    context 'when an inner schema has unevaluatedItems' do
      let(:schemas) do
        {
          'Target' => {
            'allOf' => [{ 'prefixItems' => [{ 'type' => 'string' }], 'unevaluatedItems' => { 'type' => 'integer' } }],
            'unevaluatedItems' => false,
          },
        }
      end

      it 'counts every item for the outer one' do
        value = ['Ann', 3]
        expect(validate(value)).to eq value
      end
    end

    context 'when coerce_value is enabled' do
      let(:options) { ::OpenAPIParser::SchemaValidator::Options.new(coerce_value: true) }
      let(:schemas) do
        {
          'Target' => {
            'prefixItems' => [{ 'type' => 'string' }],
            'unevaluatedItems' => { 'type' => 'integer' },
          },
        }
      end

      it 'coerces the other items with the schema' do
        expect(validate(['1', '3'])).to eq ['1', 3]
      end
    end

    context 'with a 3.0 document' do
      let(:openapi_version) { '3.0.3' }
      let(:schemas) do
        {
          'Target' => {
            'allOf' => [{ 'type' => 'array', 'minItems' => 1 }],
            'unevaluatedItems' => false,
          },
        }
      end

      it 'checks the keyword in the same way' do
        expect { validate([1]) }.to raise_error(
          OpenAPIParser::FalseSchemaError,
          %r{#/components/schemas/Target/unevaluatedItems},
        )
      end
    end
  end
end
