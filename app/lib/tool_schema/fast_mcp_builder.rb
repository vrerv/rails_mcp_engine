# typed: strict
# frozen_string_literal: true

require 'sorbet-runtime'

module ToolSchema
  module FastMcpBuilder
    extend T::Sig

    sig { params(params_ast: T::Array[T::Hash[Symbol, T.untyped]]).returns(Proc) }
    def self.arguments_block(params_ast)
      proc do
        params_ast.each do |param|
          FastMcpBuilder.build_param(self, param)
        end
      end
    end

    sig { params(ctx: BasicObject, param: T::Hash[Symbol, T.untyped]).void }
    def self.build_param(ctx, param)
      wrapper = param[:required] ? ctx.required(param[:name]) : ctx.optional(param[:name])

      node = case param[:type]
             when :object
               wrapper.hash do
                 (param[:children] || []).each do |child|
                   FastMcpBuilder.build_param(self, child)
                 end
               end
             when :array
               item = param[:item_type]
               if item && scalar_type?(item[:type])
                 wrapper.array(scalar_type(item[:type]))
               elsif item&.dig(:type) == :object
                 wrapper.array(:hash) do
                   (item[:children] || []).each do |child|
                     FastMcpBuilder.build_param(self, child)
                   end
                 end
               else
                 wrapper.array(:any)
               end
             else
               type = scalar_type(param[:type])
               param[:nullable] ? wrapper.maybe(type) : wrapper.value(type)
             end

      node.description(param[:description]) if param[:description]
    end

    # Dry::Schema emits JSON number for :float but rejects integers. FastMCP
    # validates this copy and passes the original arguments to the service.
    sig { returns(T.untyped) }
    def self.number_type
      Dry::Types['strict.float'].constructor { |value| value.is_a?(Integer) ? value.to_f : value }
    end

    sig { params(type: T.untyped).returns(T::Boolean) }
    def self.scalar_type?(type)
      %i[string integer float number boolean any].include?(type)
    end

    sig { params(type: T.untyped).returns(T.untyped) }
    def self.scalar_type(type)
      type == :number ? number_type : scalar_symbol(type)
    end

    sig { params(type: T.untyped).returns(Symbol) }
    def self.scalar_symbol(type)
      case type
      when :string then :string
      when :integer then :integer
      when :float then :float
      when :boolean then :bool
      else :any
      end
    end
  end
end
