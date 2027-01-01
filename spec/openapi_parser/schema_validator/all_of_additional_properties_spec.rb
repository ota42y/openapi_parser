require 'json'
require 'tmpdir'
require_relative '../../spec_helper'

RSpec.describe 'additionalProperties in an allOf member' do
  let(:options) { ::OpenAPIParser::SchemaValidator::Options.new }
  let(:schemas) { { 'Target' => { 'allOf' => members } } }
  let(:schema) { build(schemas) }
  let(:id_member) { { 'type' => 'object', 'properties' => { 'id' => { 'type' => 'integer' } } } }

  def build(schemas)
    raw = {
      'openapi' => openapi_version,
      'info' => { 'title' => 'test', 'version' => '1.0' },
      'paths' => {},
      'components' => { 'schemas' => schemas },
    }
    OpenAPIParser.parse(raw, strict_reference_validation: true).components.schemas['Target']
  end

  def validate(value)
    OpenAPIParser::SchemaValidator.validate(value, schema, options)
  end

  context 'with a 3.1 document' do
    let(:openapi_version) { '3.1.0' }

    context 'when a member has an additionalProperties schema' do
      let(:members) { [id_member, { 'type' => 'object', 'additionalProperties' => { 'type' => 'string' } }] }

      it 'accepts a property that the schema accepts' do
        value = { 'color' => 'red' }
        expect(validate(value)).to eq value
      end

      it 'rejects a property that the schema rejects' do
        expect { validate({ 'color' => 2 }) }.to raise_error(
          OpenAPIParser::ValidateError, %r{Target/allOf/1/additionalProperties expected string}
        )
      end

      it 'checks a property that another member defines too' do
        expect { validate({ 'id' => 1 }) }.to raise_error(OpenAPIParser::ValidateError, %r{Target/allOf/1/additionalProperties expected string})
      end
    end

    context 'when a member has additionalProperties: false' do
      let(:members) { [id_member.merge('additionalProperties' => false), { 'type' => 'object', 'properties' => { 'name' => { 'type' => 'string' } } }] }

      it 'accepts the properties of the member' do
        value = { 'id' => 1 }
        expect(validate(value)).to eq value
      end

      it 'rejects a property that only another member defines' do
        expect { validate({ 'id' => 1, 'name' => 'Ann' }) }.to raise_error(
          OpenAPIParser::NotExistPropertyDefinition, %r{Target/allOf/0 does not define properties: name}
        )
      end
    end

    context 'when unevaluatedProperties: false is next to allOf instead' do
      let(:schemas) do
        {
          'Target' => {
            'allOf' => [id_member, { 'type' => 'object', 'properties' => { 'name' => { 'type' => 'string' } } }],
            'unevaluatedProperties' => false,
          },
        }
      end

      it 'accepts the properties of every member and rejects the others' do
        value = { 'id' => 1, 'name' => 'Ann' }
        expect(validate(value)).to eq value
        expect { validate(value.merge('color' => 2)) }.to raise_error(OpenAPIParser::NotExistPropertyDefinition)
      end
    end

    context 'when additionalProperties: false is next to $ref in a member' do
      let(:schemas) { { 'Id' => id_member, 'Target' => { 'allOf' => [{ '$ref' => '#/components/schemas/Id', 'additionalProperties' => false }] } } }

      it 'rejects the properties that only the referenced schema defines' do
        expect { validate({ 'id' => 1 }) }.to raise_error(OpenAPIParser::NotExistPropertyDefinition, %r{Target/allOf/0 does not define properties: id})
      end
    end

    context 'when every member has additionalProperties: false and the value has a property named discriminator' do
      let(:members) { [id_member.merge('additionalProperties' => false)] }

      it 'rejects the property' do
        expect { validate({ 'id' => 1, 'discriminator' => 'x' }) }.to raise_error(OpenAPIParser::NotExistPropertyDefinition, /does not define properties: discriminator/)
      end
    end

    context 'when coerce_value is on' do
      let(:options) { ::OpenAPIParser::SchemaValidator::Options.new(coerce_value: true) }
      let(:members) { [{ 'type' => 'object', 'additionalProperties' => { 'type' => 'integer' } }] }

      it 'coerces the properties with the schema' do
        expect(validate({ 'count' => '3' })).to eq({ 'count' => 3 })
      end
    end
  end

  context 'with a 3.0 document' do
    let(:openapi_version) { '3.0.3' }

    context 'when a member has an additionalProperties schema' do
      let(:members) { [id_member, { 'type' => 'object', 'additionalProperties' => { 'type' => 'string' } }] }

      it 'does not check a property that another member defines' do
        value = { 'id' => 1, 'color' => 'red' }
        expect(validate(value)).to eq value
      end

      it 'rejects a property that no member defines and the schema rejects' do
        expect { validate({ 'id' => 1, 'color' => 2 }) }.to raise_error(
          OpenAPIParser::ValidateError, %r{Target/allOf/1/additionalProperties expected string}
        )
      end

      context 'when the property matches patternProperties of another member' do
        let(:id_member) { { 'type' => 'object', 'patternProperties' => { '^x-' => { 'type' => 'integer' } } } }

        it 'does not check the property' do
          value = { 'x-id' => 1, 'color' => 'red' }
          expect(validate(value)).to eq value
        end
      end

      context 'when the property is defined next to allOf' do
        let(:schemas) do
          { 'Target' => id_member.merge('allOf' => [{ 'type' => 'object', 'additionalProperties' => { 'type' => 'string' } }]) }
        end

        it 'does not check the property' do
          value = { 'id' => 1 }
          expect(validate(value)).to eq value
        end
      end
    end

    context 'when one member has additionalProperties: false' do
      let(:members) { [id_member.merge('additionalProperties' => false), other_member] }
      let(:other_member) { { 'type' => 'object', 'properties' => { 'name' => { 'type' => 'string' } } } }

      it 'accepts a property that another member defines' do
        value = { 'id' => 1, 'name' => 'Ann' }
        expect(validate(value)).to eq value
      end

      it 'rejects a property that no member defines' do
        expect { validate({ 'id' => 1, 'name' => 'Ann', 'color' => 2 }) }.to raise_error(
          OpenAPIParser::NotExistPropertyDefinition, %r{Target/allOf/0 does not define properties: color}
        )
      end

      context 'when another member gives additionalProperties: true' do
        let(:other_member) { { 'type' => 'object', 'additionalProperties' => true } }

        it 'accepts any other property' do
          value = { 'id' => 1, 'color' => 2 }
          expect(validate(value)).to eq value
        end
      end

      context 'when the other member has no type' do
        let(:other_member) { { 'properties' => { 'name' => { 'type' => 'string' } } } }

        it 'accepts a property that the other member defines' do
          value = { 'id' => 1, 'name' => 'Ann' }
          expect(validate(value)).to eq value
        end
      end

      context 'when the other member has several patternProperties' do
        let(:other_member) { { 'type' => 'object', 'patternProperties' => { '^x-' => { 'type' => 'integer' }, '^y-' => { 'type' => 'integer' } } } }

        it 'accepts a property that matches one of the patterns' do
          value = { 'id' => 1, 'x-a' => 2 }
          expect(validate(value)).to eq value
        end
      end

      context 'when the members are $ref' do
        let(:schemas) do
          {
            'Id' => id_member.merge('additionalProperties' => false),
            'Name' => other_member,
            'Target' => { 'allOf' => [{ '$ref' => '#/components/schemas/Id' }, { '$ref' => '#/components/schemas/Name' }] },
          }
        end

        it 'sees the referenced properties and reports the referenced schema' do
          value = { 'id' => 1, 'name' => 'Ann' }
          expect(validate(value)).to eq value
          expect { validate(value.merge('color' => 2)) }.to raise_error(
            OpenAPIParser::NotExistPropertyDefinition, %r{#/components/schemas/Id does not define properties: color}
          )
        end
      end

      context 'when the other member is an allOf that defines the property' do
        let(:other_member) { { 'allOf' => [{ 'type' => 'object', 'properties' => { 'name' => { 'type' => 'string' } } }] } }

        it 'accepts the property' do
          value = { 'id' => 1, 'name' => 'Ann' }
          expect(validate(value)).to eq value
        end

        it 'rejects a property that no schema defines' do
          expect { validate({ 'id' => 1, 'color' => 2 }) }.to raise_error(OpenAPIParser::NotExistPropertyDefinition, %r{Target/allOf/0 does not define properties: color})
        end
      end

      context 'when the member is in an allOf inside another member' do
        let(:members) { [{ 'allOf' => [id_member.merge('additionalProperties' => false)] }, other_member] }

        it 'accepts a property that the outer allOf defines' do
          value = { 'id' => 1, 'name' => 'Ann' }
          expect(validate(value)).to eq value
          expect { validate(value.merge('color' => 2)) }.to raise_error(
            OpenAPIParser::NotExistPropertyDefinition, %r{Target/allOf/0/allOf/0 does not define properties: color}
          )
        end
      end

      context 'when the property is defined next to allOf' do
        let(:schemas) { { 'Target' => other_member.merge('allOf' => [id_member.merge('additionalProperties' => false)]) } }

        it 'accepts the property' do
          value = { 'id' => 1, 'name' => 'Ann' }
          expect(validate(value)).to eq value
        end
      end

      context 'when the other member has oneOf' do
        let(:other_member) { { 'oneOf' => [{ 'type' => 'object', 'properties' => { 'email' => { 'type' => 'string' } }, 'required' => ['email'] }, { 'type' => 'object', 'properties' => { 'tel' => { 'type' => 'string' } }, 'required' => ['tel'] }] } }

        it 'accepts a property that a oneOf member defines' do
          value = { 'id' => 1, 'email' => 'a' }
          expect(validate(value)).to eq value
        end

        context 'when the oneOf members have additionalProperties: false' do
          let(:members) { [{ 'oneOf' => [{ 'type' => 'object', 'properties' => { 'email' => { 'type' => 'string' } }, 'additionalProperties' => false }, { 'type' => 'object', 'properties' => { 'tel' => { 'type' => 'string' } }, 'additionalProperties' => false }] }] }

          it 'still checks each oneOf member by itself' do
            value = { 'email' => 'a' }
            expect(validate(value)).to eq value
            expect { validate({ 'email' => 'a', 'tel' => 'b' }) }.to raise_error(OpenAPIParser::NotOneOf)
          end
        end
      end

      context 'when an outer allOf member gives additionalProperties: true' do
        let(:members) { [{ 'type' => 'object', 'additionalProperties' => true }, { 'allOf' => [id_member.merge('additionalProperties' => false)] }] }

        it 'accepts any other property' do
          value = { 'id' => 1, 'color' => 2 }
          expect(validate(value)).to eq value
        end
      end

      context 'when the other member is a boolean schema' do
        let(:other_member) { true }

        it 'rejects a property that no member defines' do
          expect { validate({ 'id' => 1, 'color' => 2 }) }.to raise_error(OpenAPIParser::NotExistPropertyDefinition)
        end
      end

      context 'when a discriminator in another member picks a child that defines the property' do
        let(:schemas) do
          {
            'Pet' => { 'type' => 'object', 'properties' => { 'petType' => { 'type' => 'string' } }, 'discriminator' => { 'propertyName' => 'petType' } },
            'Cat' => { 'allOf' => [{ '$ref' => '#/components/schemas/Pet' }, { 'type' => 'object', 'properties' => { 'lives' => { 'type' => 'integer' } } }] },
            'Target' => { 'allOf' => [{ '$ref' => '#/components/schemas/Pet' }, { 'type' => 'object', 'additionalProperties' => false }] },
          }
        end

        it 'accepts the property' do
          value = { 'petType' => 'Cat', 'lives' => 9 }
          [false, { 'type' => 'string' }].each do |additional_properties|
            schemas['Target']['allOf'][1]['additionalProperties'] = additional_properties
            expect(OpenAPIParser::SchemaValidator.validate(value, build(schemas), options)).to eq value
            expect { OpenAPIParser::SchemaValidator.validate(value.merge('color' => 2), build(schemas), options) }.to raise_error(OpenAPIParser::OpenAPIError)
          end
        end

        it 'rejects the property from 3.0.4, where the discriminator does not pick a child' do
          raw_schemas = schemas
          raw = { 'openapi' => '3.0.4', 'info' => {}, 'paths' => {}, 'components' => { 'schemas' => raw_schemas } }
          target = OpenAPIParser.parse(raw, strict_reference_validation: true).components.schemas['Target']
          expect { OpenAPIParser::SchemaValidator.validate({ 'petType' => 'Cat', 'lives' => 9 }, target, options) }.to raise_error(OpenAPIParser::NotExistPropertyDefinition, /lives/)
        end
      end

      context 'when a schema between the parent and the child of a discriminator is checked' do
        let(:schemas) do
          {
            'Animal' => { 'type' => 'object', 'properties' => { 'kind' => { 'type' => 'string' } }, 'discriminator' => { 'propertyName' => 'kind' } },
            'Target' => { 'allOf' => [{ '$ref' => '#/components/schemas/Animal' }, id_member.merge('additionalProperties' => false)] },
            'Cat' => { 'allOf' => [{ '$ref' => '#/components/schemas/Target' }, { 'type' => 'object', 'properties' => { 'lives' => { 'type' => 'integer' } } }] },
          }
        end

        it 'accepts a property that the child defines' do
          value = { 'kind' => 'Cat', 'id' => 1, 'lives' => 9 }
          expect(validate(value)).to eq value
          expect { validate(value.merge('color' => 2)) }.to raise_error(OpenAPIParser::NotExistPropertyDefinition, /properties: color/)
        end
      end

      context 'when only the discriminator of another member names the property' do
        let(:schemas) do
          {
            'Cat' => { 'type' => 'object', 'properties' => { 'lives' => { 'type' => 'integer' } } },
            'Target' => { 'allOf' => [id_member.merge('additionalProperties' => false), { 'oneOf' => [{ '$ref' => '#/components/schemas/Cat' }], 'discriminator' => { 'propertyName' => 'petType' } }] },
          }
        end

        it 'accepts the property' do
          value = { 'petType' => 'Cat', 'lives' => 9, 'id' => 1 }
          expect(validate(value)).to eq value
        end
      end

      context 'when the child of a discriminator has a discriminator too' do
        let(:schemas) do
          {
            'Target' => { 'type' => 'object', 'discriminator' => { 'propertyName' => 'kind' } },
            'Mammal' => { 'type' => 'object', 'discriminator' => { 'propertyName' => 'species' } },
            'Cat' => { 'allOf' => [id_member.merge('additionalProperties' => false), { 'type' => 'object' }] },
          }
        end

        it 'accepts both discriminator properties' do
          value = { 'kind' => 'Mammal', 'species' => 'Cat', 'id' => 1 }
          expect(validate(value)).to eq value
          expect { validate(value.merge('color' => 2)) }.to raise_error(OpenAPIParser::NotExistPropertyDefinition, /properties: color/)
        end
      end

      context 'when oneOf members have an allOf' do
        let(:schemas) do
          {
            'Id' => { 'allOf' => [id_member.merge('additionalProperties' => false)] },
            'Name' => { 'allOf' => [other_member.merge('additionalProperties' => false)] },
            'Target' => {
              'type' => 'object',
              'properties' => { 'id' => {}, 'name' => {} },
              'oneOf' => [{ '$ref' => '#/components/schemas/Id' }, { '$ref' => '#/components/schemas/Name' }],
            },
          }
        end

        it 'checks each member by itself, without the properties defined outside oneOf' do
          value = { 'id' => 1 }
          expect(validate(value)).to eq value
          expect { validate({ 'id' => 1, 'name' => 'Ann' }) }.to raise_error(OpenAPIParser::NotOneOf)
        end
      end

      context 'when a discriminator in an unused anyOf member could pick a child' do
        let(:other_member) { { 'anyOf' => [{ 'type' => 'object' }, { '$ref' => '#/components/schemas/Pet' }] } }
        let(:schemas) do
          {
            'Pet' => { 'type' => 'object', 'discriminator' => { 'propertyName' => 'petType' } },
            'Target' => { 'allOf' => members },
          }
        end

        it 'rejects a property that no schema defines' do
          expect { validate({ 'id' => 1, 'color' => 2 }) }.to raise_error(OpenAPIParser::NotExistPropertyDefinition, /properties: color/)
        end
      end

      context 'when the parent and the child do not define the discriminator property' do
        let(:schemas) do
          {
            'Target' => { 'type' => 'object', 'discriminator' => { 'propertyName' => 'petType' } },
            'Cat' => { 'allOf' => members },
          }
        end

        it 'accepts the discriminator property' do
          value = { 'petType' => 'Cat', 'id' => 1 }
          expect(validate(value)).to eq value
          expect { validate(value.merge('color' => 2)) }.to raise_error(OpenAPIParser::NotExistPropertyDefinition, /properties: color/)
        end
      end

      context 'when a discriminator next to allOf names another schema' do
        let(:schemas) do
          {
            'Other' => { 'type' => 'object', 'properties' => { 'color' => {} } },
            'Target' => { 'allOf' => members, 'discriminator' => { 'propertyName' => 'petType' } },
          }
        end

        it 'does not see the other schema, because the discriminator does not pick it' do
          expect(validate({ 'petType' => 'Other', 'id' => 1 })).to eq({ 'petType' => 'Other', 'id' => 1 })
          expect { validate({ 'petType' => 'Other', 'color' => 2 }) }.to raise_error(OpenAPIParser::NotExistPropertyDefinition, /properties: color/)
        end
      end

      context 'when the parent is also in an unused anyOf member' do
        let(:schemas) do
          pet = { '$ref' => '#/components/schemas/Pet' }
          {
            'Pet' => { 'type' => 'object', 'discriminator' => { 'propertyName' => 'petType' } },
            'Cat' => { 'type' => 'object', 'properties' => { 'lives' => { 'type' => 'integer' } } },
            'Target' => { 'allOf' => [{ 'anyOf' => [{ 'type' => 'object' }, pet] }, pet, { 'type' => 'object', 'additionalProperties' => false }] },
          }
        end

        it 'accepts a property that the child defines' do
          value = { 'petType' => 'Cat', 'lives' => 9 }
          expect(validate(value)).to eq value
        end
      end

      context 'when the discriminator property is coerced' do
        let(:options) { ::OpenAPIParser::SchemaValidator::Options.new(coerce_value: true) }
        let(:schemas) do
          kind = { 'type' => 'object', 'properties' => { 'kind' => { 'type' => 'integer' } } }
          {
            'Pet' => kind.merge('discriminator' => { 'propertyName' => 'kind', 'mapping' => { '1' => '#/components/schemas/Cat' } }),
            'Cat' => { 'type' => 'object', 'properties' => { 'kind' => { 'type' => 'integer' }, 'lives' => { 'type' => 'integer' } } },
            'Target' => { 'allOf' => [{ '$ref' => '#/components/schemas/Pet' }, { 'type' => 'object', 'additionalProperties' => false }] },
          }
        end

        it 'finds the child with the original value' do
          expect(validate({ 'kind' => '1', 'lives' => '9' })).to eq({ 'kind' => 1, 'lives' => 9 })
        end
      end

      context 'when the child that a discriminator picks is a parent too' do
        let(:schemas) do
          {
            'Animal' => { 'type' => 'object', 'discriminator' => { 'propertyName' => 'kind' } },
            'Mammal' => { 'type' => 'object', 'discriminator' => { 'propertyName' => 'species' } },
            'Cat' => { 'type' => 'object', 'properties' => { 'lives' => { 'type' => 'integer' } } },
            'Cats' => { 'allOf' => [{ '$ref' => '#/components/schemas/Animal' }, { 'type' => 'object', 'additionalProperties' => false }] },
            'Target' => { 'type' => 'array', 'items' => { '$ref' => '#/components/schemas/Cats' } },
          }
        end

        it 'accepts a property that the last child defines, in every item' do
          value = [{ 'kind' => 'Mammal', 'species' => 'Cat', 'lives' => 9 }, { 'kind' => 'Mammal', 'species' => 'Cat', 'lives' => 8 }]
          expect(validate(value)).to eq value
          expect { validate([value.first.merge('color' => 2)]) }.to raise_error(OpenAPIParser::NotExistPropertyDefinition, /properties: color/)
        end
      end

      context 'when the child that a discriminator picks gives additionalProperties: true' do
        let(:schemas) do
          {
            'Pet' => { 'type' => 'object', 'discriminator' => { 'propertyName' => 'petType' } },
            'Cat' => { 'type' => 'object', 'additionalProperties' => true },
            'Target' => { 'allOf' => [{ '$ref' => '#/components/schemas/Pet' }, { 'type' => 'object', 'additionalProperties' => false }] },
          }
        end

        it 'accepts any other property' do
          value = { 'petType' => 'Cat', 'color' => 2 }
          expect(validate(value)).to eq value
        end
      end

      context 'when a discriminator picks a child without allOf' do
        let(:schemas) do
          {
            'Pet' => { 'type' => 'object', 'discriminator' => { 'propertyName' => 'petType' } },
            'Cat' => id_member.merge('additionalProperties' => false),
            'Target' => { 'allOf' => [{ '$ref' => '#/components/schemas/Pet' }, { 'type' => 'object', 'additionalProperties' => true }] },
          }
        end

        it 'checks the child by itself' do
          expect { validate({ 'petType' => 'Cat', 'id' => 1, 'color' => 2 }) }.to raise_error(
            OpenAPIParser::NotExistPropertyDefinition, %r{#/components/schemas/Cat does not define properties: color}
          )
        end
      end

      context 'when a pattern that is not needed is not valid in Ruby' do
        let(:members) { [id_member, { 'type' => 'object', 'patternProperties' => { '(' => {} } }] }

        it 'does not raise an error' do
          expect(validate({})).to eq({})
        end
      end

      context 'when the value is not an object' do
        let(:schemas) do
          {
            'Pet' => { 'type' => 'object', 'discriminator' => { 'propertyName' => 'petType' } },
            'Target' => { 'allOf' => [{ '$ref' => '#/components/schemas/Pet' }, *members] },
          }
        end

        it 'rejects the value' do
          expect { validate('Cat') }.to raise_error(OpenAPIParser::ValidateError, /expected object/)
        end
      end

      context 'when a discriminator picks the schema with the allOf' do
        let(:schemas) do
          {
            'Cat' => { 'allOf' => members },
            'Target' => { 'oneOf' => [{ '$ref' => '#/components/schemas/Cat' }], 'discriminator' => { 'propertyName' => 'petType' } },
          }
        end

        it 'accepts the discriminator property that no schema defines' do
          value = { 'petType' => 'Cat', 'id' => 1 }
          expect(validate(value)).to eq value
          expect { validate(value.merge('color' => 2)) }.to raise_error(OpenAPIParser::NotExistPropertyDefinition, /properties: color/)
        end
      end

      context 'when a discriminator in a member picks a schema with an allOf' do
        let(:schemas) do
          {
            'Pet' => { 'type' => 'object', 'properties' => { 'petType' => { 'type' => 'string' } }, 'discriminator' => { 'propertyName' => 'petType' } },
            'Cat' => { 'allOf' => [{ '$ref' => '#/components/schemas/Pet' }, id_member.merge('additionalProperties' => false)] },
            'Target' => { 'allOf' => [{ '$ref' => '#/components/schemas/Pet' }, other_member] },
          }
        end

        it 'accepts a property that the outer allOf defines' do
          value = { 'petType' => 'Cat', 'id' => 1, 'name' => 'Ann' }
          expect(validate(value)).to eq value
          expect { validate(value.merge('color' => 2)) }.to raise_error(OpenAPIParser::NotExistPropertyDefinition, %r{Cat/allOf/1 does not define properties: color})
        end
      end

      context 'when the schemas refer to each other' do
        let(:schemas) do
          {
            'Pet' => { 'type' => 'object', 'properties' => { 'petType' => { 'type' => 'string' } }, 'discriminator' => { 'propertyName' => 'petType' }, 'oneOf' => [{ '$ref' => '#/components/schemas/Cat' }] },
            'Cat' => { 'allOf' => [{ '$ref' => '#/components/schemas/Pet' }, id_member.merge('additionalProperties' => false)] },
            'Target' => { 'allOf' => [id_member.merge('additionalProperties' => false), { 'anyOf' => [{ 'type' => 'object' }, { '$ref' => '#/components/schemas/Pet' }] }] },
          }
        end

        it 'checks the properties without looping' do
          value = { 'petType' => 'Cat', 'id' => 1 }
          expect(validate(value)).to eq value
        end
      end

      context 'when the member that gives additionalProperties: true comes first' do
        let(:members) { [{ 'type' => 'object', 'additionalProperties' => true }, id_member.merge('additionalProperties' => false)] }

        it 'accepts any other property' do
          value = { 'id' => 1, 'color' => 2 }
          expect(validate(value)).to eq value
        end
      end

      context 'when the property is named discriminator' do
        it 'rejects the property like any other name' do
          expect { validate({ 'id' => 1, 'discriminator' => 'x' }) }.to raise_error(OpenAPIParser::NotExistPropertyDefinition, /properties: discriminator/)
        end
      end

      context 'when the member has no type' do
        let(:members) { [{ 'additionalProperties' => false }, other_member] }

        it 'rejects a property that no member defines' do
          expect { validate({ 'color' => 2 }) }.to raise_error(OpenAPIParser::NotExistPropertyDefinition)
        end
      end
    end

    context 'when coerce_value is on' do
      let(:options) { ::OpenAPIParser::SchemaValidator::Options.new(coerce_value: true) }
      let(:members) { [id_member, { 'type' => 'object', 'additionalProperties' => { 'type' => 'number' } }] }

      it 'coerces only the properties that no member defines with the schema' do
        expect(validate({ 'id' => '1', 'rate' => '2.5' })).to eq({ 'id' => 1, 'rate' => 2.5 })
      end
    end
  end

  context 'when a document and a file that it refers to have different versions' do
    def validate_with_file(version, file_version, file_schemas, members, value = { 'id' => 1 })
      Dir.mktmpdir do |dir|
        document = { 'info' => {}, 'paths' => {} }
        File.write("#{dir}/file.json", document.merge('openapi' => file_version, 'components' => { 'schemas' => file_schemas }).to_json)
        File.write("#{dir}/main.json", document.merge('openapi' => version, 'components' => { 'schemas' => { 'Target' => { 'allOf' => members } } }).to_json)
        schema = OpenAPIParser.load("#{dir}/main.json", strict_reference_validation: true).components.schemas['Target']
        OpenAPIParser::SchemaValidator.validate(value, schema, options)
      end
    end

    it 'follows the document that has the allOf' do
      file_schemas = { 'Closed' => { 'type' => 'object', 'additionalProperties' => false } }
      members = [id_member, { '$ref' => 'file.json#/components/schemas/Closed' }]
      expect(validate_with_file('3.0.3', '3.1.0', file_schemas, members)).to eq({ 'id' => 1 })
      expect { validate_with_file('3.1.0', '3.0.3', file_schemas, members) }.to raise_error(OpenAPIParser::NotExistPropertyDefinition, /properties: id/)
    end

    it 'finds the child of a discriminator in the file' do
      file_schemas = {
        'Pet' => { 'type' => 'object', 'properties' => { 'petType' => {} }, 'discriminator' => { 'propertyName' => 'petType', 'mapping' => { 'cat' => '#/components/schemas/Cat' } } },
        'Cat' => { 'type' => 'object', 'properties' => { 'id' => {} } },
      }
      members = [{ '$ref' => 'file.json#/components/schemas/Pet' }, { 'type' => 'object', 'additionalProperties' => false }]
      value = { 'petType' => 'cat', 'id' => 1 }
      expect(validate_with_file('3.0.3', '3.0.3', file_schemas, members, value)).to eq value
    end

    it 'does not open a file for a discriminator that is not used' do
      file_schemas = { 'Pet' => { 'type' => 'object', 'discriminator' => { 'propertyName' => 'petType', 'mapping' => { 'dog' => 'Dog' } } } }
      unused = { 'anyOf' => [{ 'type' => 'object' }, { '$ref' => 'file.json#/components/schemas/Pet' }] }
      value = { 'petType' => 'dog' }
      expect(validate_with_file('3.0.3', '3.0.3', file_schemas, [id_member, unused], value)).to eq value
      expect { validate_with_file('3.0.3', '3.0.3', file_schemas, [id_member.merge('additionalProperties' => false), unused], { 'petType' => 'dog', 'color' => 2 }) }.to raise_error(
        OpenAPIParser::NotExistPropertyDefinition, /properties: color/
      )
    end

    it 'checks the other members before it looks for the child of a discriminator' do
      file_schemas = { 'Pet' => { 'type' => 'object', 'discriminator' => { 'propertyName' => 'petType', 'mapping' => { 'dog' => 'Dog' } } } }
      closed = { 'type' => 'object', 'additionalProperties' => false }
      members = [closed, { 'type' => 'object', 'required' => ['id'] }, { '$ref' => 'file.json#/components/schemas/Pet' }]
      expect { validate_with_file('3.0.3', '3.0.3', file_schemas, members, { 'petType' => 'dog' }) }.to raise_error(OpenAPIParser::NotExistRequiredKey)
    end

    it 'sees the properties of a 3.1 schema with keywords next to $ref' do
      closed = { 'type' => 'object', 'additionalProperties' => false }
      [
        { 'Name' => {}, 'Id' => { '$ref' => '#/components/schemas/Name' }.merge(id_member) },
        { 'Name' => id_member, 'Id' => { '$ref' => '#/components/schemas/Name', 'maxProperties' => 5 } },
      ].each do |file_schemas|
        expect(validate_with_file('3.0.3', '3.1.0', file_schemas, [closed, { '$ref' => 'file.json#/components/schemas/Id' }])).to eq({ 'id' => 1 })
      end
    end
  end
end
