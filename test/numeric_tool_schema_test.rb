# frozen_string_literal: true

require 'test_helper'

# Exercise both tool factories with a real Sorbet signature.
class NumericToolSchemaTest < Minitest::Test
  class ProgressService
    extend T::Sig
    extend ToolMeta

    tool_name 'numeric_progress'
    tool_description 'Return progress and bounds'
    tool_param :progress, description: 'Progress', required: false

    sig { params(values: T::Array[Numeric], limit: Numeric, progress: T.nilable(Numeric)).returns(T::Array[T.untyped]) }
    def call(values:, limit:, progress: nil)
      [values, limit, progress]
    end
  end

  class NullableValuesService
    extend T::Sig
    extend ToolMeta

    tool_name 'nullable_values'
    tool_description 'Return nullable numbers'

    sig { params(values: T::Array[T.nilable(Numeric)]).returns(T::Array[T.nilable(Numeric)]) }
    def call(values:)
      values
    end
  end

  def setup
    @schema = ToolSchema::Builder.build(ProgressService)
    @tool = ToolSchema::FastMcpFactory.build(ProgressService, @schema)
    @args = { values: [1, 0.5], limit: 1 }
  end

  def test_ruby_llm_numbers
    tool = ToolSchema::RubyLlmFactory.build(ProgressService, @schema).new
    json = tool.respond_to?(:params_schema) ? tool.params_schema : tool.parameters_schema
    assert_equal 'number', json.dig('properties', 'progress', 'type')
    refute_includes Array(json['required']), 'progress'
    assert_equal 'number', json.dig('properties', 'values', 'items', 'type')
    assert_equal 'number', json.dig('properties', 'limit', 'type')
  end

  def test_fast_mcp_numbers
    properties = @tool.input_schema_to_json[:properties]
    assert_equal %w[null number], properties.dig(:progress, :type).sort
    assert_equal 'number', properties.dig(:values, :items, :type)
    assert_equal 'number', properties.dig(:limit, :type)
  end

  def test_fast_mcp_preserves_original_values
    assert @tool.input_schema.call(@args).success?
    [nil, 0, 0.5, 1, (2**60) + 1].each do |value|
      result, = @tool.new.call_with_schema_validation!(**@args, progress: value)
      assert_same value, result.last
    end
  end

  def nullable_tool
    schema = ToolSchema::Builder.build(NullableValuesService)
    ToolSchema::FastMcpFactory.build(NullableValuesService, schema)
  end

  def test_fast_mcp_nullable_number_items
    tool = nullable_tool
    values = [1, nil, 0.5]
    assert_equal %w[null number], tool.input_schema_to_json.dig(:properties, :values, :items, :type).sort
    result, = tool.new.call_with_schema_validation!(values: values)
    assert_equal values, result
    assert_instance_of Integer, result.first
  end

  def test_fast_mcp_array_nullability
    tool = nullable_tool
    refute tool.input_schema.call(values: nil).success?
    refute tool.input_schema.call(values: [nil, {}]).success?
    refute @tool.input_schema.call(**@args, values: [nil]).success?
  end

  def test_fast_mcp_rejects_invalid_values
    [{}, '1', false].each do |value|
      refute @tool.input_schema.call(**@args, progress: value).success?
      refute @tool.input_schema.call(**@args, values: [value]).success?
    end
    refute @tool.input_schema.call(**@args, limit: nil).success?
  end
end
