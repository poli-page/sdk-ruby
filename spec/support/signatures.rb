# frozen_string_literal: true

require "pathname"
require "rbs"

# Compares the RBS signatures of a `sig/` directory with reflection on `lib/`:
# the public modules and classes, their public methods, the keywords of each
# method and whether each is required, and their public constants, both ways.
# `PoliPage::Internal` is convention-private and has no signatures. Positional
# arguments and types are not compared.
class PoliPageSignatures
  # Public in Ruby, private by name.
  IGNORED_METHODS = [:_strict_new].freeze

  # Methods whose splat is forwarded: their keywords are those of the target.
  FORWARDED_KEYWORDS = {
    "PoliPage::Resources::Documents#thumbnails" => PoliPage::ThumbnailOptions.method(:new)
  }.freeze

  def initialize(sig_dir)
    loader = RBS::EnvironmentLoader.new
    loader.add(library: "pathname")
    loader.add(path: Pathname(sig_dir))
    @env = RBS::Environment.from_loader(loader).resolve_type_names
    @builder = RBS::DefinitionBuilder.new(env: @env)
  end

  # @return [Array<String>] one line per disagreement, empty when there is none
  def differences
    lib = lib_modules
    sig = sig_module_names
    one_sided("module", lib.map(&:name), sig) +
      lib.select { |mod| sig.include?(mod.name) }.flat_map { |mod| compare(mod) }
  end

  # @return [String] the return type `sig/` declares for an instance method
  def return_type(class_name, method_name)
    definition = @builder.build_instance(type_name(class_name))
    definition.methods.fetch(method_name).method_types.first.type.return_type.to_s
  end

  private

  def compare(mod)
    constants = one_sided("constant", lib_constants(mod), sig_constants(mod.name))
    constants + compare_methods("#{mod.name}#", lib_instance_methods(mod), sig_methods(mod.name, :instance)) +
      compare_methods("#{mod.name}.", lib_singleton_methods(mod), sig_methods(mod.name, :singleton))
  end

  def compare_methods(prefix, lib, sig)
    one_sided("method", lib.keys.map { |name| "#{prefix}#{name}" }, sig.keys.map { |name| "#{prefix}#{name}" }) +
      (lib.keys & sig.keys).flat_map { |name| compare_keywords("#{prefix}#{name}", lib[name], sig[name]) }
  end

  # One line for each overload that does not take the keywords of `lib/`.
  def compare_keywords(method, lib, overloads)
    overloads.reject { |keywords| keywords == lib }.map do |keywords|
      "keywords of #{method}: lib/ has #{describe(lib)}, sig/ has #{describe(keywords)}"
    end
  end

  def one_sided(kind, lib, sig)
    (lib - sig).map { |name| "#{kind} #{name} is in lib/, not in sig/" } +
      (sig - lib).map { |name| "#{kind} #{name} is in sig/, not in lib/" }
  end

  def describe(keywords)
    words = keywords.sort.map { |name, required| required ? name : "?#{name}" }
    "(#{words.join(", ")})"
  end

  # --- lib/ ---

  def lib_modules(mod = PoliPage)
    nested = mod.constants(false).map { |name| mod.const_get(name, false) }.grep(Module)
    [mod] + (nested - [PoliPage::Internal]).flat_map { |child| lib_modules(child) }
  end

  def lib_constants(mod)
    mod.constants(false).reject { |name| mod.const_get(name, false).is_a?(Module) }
       .map { |name| "#{mod.name}::#{name}" }
  end

  # The module itself and the gem's own ancestors (superclasses and mixins).
  def own_ancestors(mod)
    ancestors = mod.is_a?(Class) ? mod.ancestors : [mod]
    ancestors.select { |a| a == PoliPage || a.name.to_s.start_with?("PoliPage::") }
  end

  def lib_instance_methods(mod)
    names = own_ancestors(mod).flat_map { |a| a.public_instance_methods(false) }
    names << :initialize if mod.is_a?(Class) && mod.instance_method(:initialize).source_location
    names.uniq.to_h { |name| [name, instance_keywords(mod, name)] }
  end

  # A forwarding method is read from its target only while it takes nothing
  # but the splat: keywords of its own are compared as they are.
  def instance_keywords(mod, name)
    keywords = keywords_of(mod.instance_method(name))
    target = FORWARDED_KEYWORDS["#{mod.name}##{name}"]
    target && keywords == { "**" => true } ? keywords_of(target) : keywords
  end

  # Methods written in Ruby only: `Data` defines its own in C.
  def lib_singleton_methods(mod)
    methods = ruby_singleton_methods(mod).to_h { |name| [name, keywords_of(mod.method(name))] }
    methods[:new] ||= data_constructor_keywords(mod) if data_class?(mod)
    methods
  end

  def ruby_singleton_methods(mod)
    names = own_ancestors(mod).flat_map { |a| a.singleton_class.public_instance_methods(false) }.uniq
    (names - IGNORED_METHODS).select { |name| mod.method(name).source_location }
  end

  def data_class?(mod)
    mod.is_a?(Class) && mod <= Data
  end

  # A `Data` class takes its members, all required, unless its own
  # `initialize` says otherwise.
  def data_constructor_keywords(mod)
    initialize = mod.instance_method(:initialize)
    return keywords_of(initialize) if initialize.source_location

    mod.members.to_h { |member| [member.to_s, true] }
  end

  def keywords_of(method)
    method.parameters.each_with_object({}) do |(kind, name), keywords|
      case kind
      when :keyreq, :key then keywords[name.to_s] = kind == :keyreq
      when :keyrest then keywords["**"] = true
      end
    end
  end

  # --- sig/ ---

  def type_name(name)
    RBS::TypeName.parse("::#{name}")
  end

  def sig_module_names
    names = @env.class_decls.keys.map { |key| key.to_s.delete_prefix("::") }
    names.select { |name| name == "PoliPage" || name.start_with?("PoliPage::") }
  end

  def sig_constants(module_name)
    names = @env.constant_decls.keys.map { |key| key.to_s.delete_prefix("::") }
    names.select { |name| name.rpartition("::").first == module_name }
  end

  # The public methods (and `initialize`) declared by the gem's signatures,
  # inherited ones included, with the keywords of each overload. `new` is
  # compared for `Data` classes only: elsewhere it stands for `initialize`.
  def sig_methods(module_name, kind)
    definition = @builder.public_send(:"build_#{kind}", type_name(module_name))
    methods = definition.methods.select { |name, method| declared?(name, method) }
    methods.delete(:new) unless data_class?(Object.const_get(module_name))
    methods.transform_values { |method| method.method_types.map { |type| sig_keywords(type.type) } }
  end

  def declared?(name, method)
    (method.public? || name == :initialize) &&
      method.defs.any? { |d| d.defined_in.to_s.start_with?("::PoliPage") }
  end

  def sig_keywords(function)
    keywords = function.required_keywords.keys.to_h { |name| [name.to_s, true] }
    function.optional_keywords.each_key { |name| keywords[name.to_s] = false }
    keywords["**"] = true if function.rest_keywords
    keywords
  end
end
