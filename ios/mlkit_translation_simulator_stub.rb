# Lets apps that use react-native-mlkit-translation build for arm64 iOS simulators (the only simulators Xcode 27
# offers). Loaded by RNMLKitTranslation.podspec; apps change nothing.
#
# Google ships ML Kit as fat static frameworks whose arm64 slice is device code only, and its pods set
# `EXCLUDED_ARCHS[sdk=iphonesimulator*] = arm64` on the app. After the Podfile's `post_install`, this script edits the
# generated xcconfig files:
# - removes `arm64` from that exclusion in the app targets and the ML Kit pod targets;
# - for arm64 simulator builds only, stops linking the ML Kit frameworks and compiles RNMLKitTranslation with
#   RNMLKIT_TRANSLATION_SIMULATOR_STUB, so every native call except releaseTranslator rejects UNSUPPORTED_ON_SIMULATOR
#   (ios/MLKitTranslationSimulatorStub.mm).
# Device builds and x86_64 simulator builds keep ML Kit unchanged.
#
# The arm64 simulator condition sits on helper settings (RNMLKIT_TRANSLATION_MLKIT_LDFLAGS,
# RNMLKIT_TRANSLATION_SIMULATOR_STUB_DEFINITIONS) that OTHER_LDFLAGS and GCC_PREPROCESSOR_DEFINITIONS reference, not on
# those settings themselves: an app target that sets `OTHER_LDFLAGS = $(inherited) -ObjC` (as React Native templates
# do) makes Xcode ignore a conditional `OTHER_LDFLAGS[...]` from the xcconfig, but `$(inherited)` still expands the
# helper settings with their conditions.
#
# It skips an app target that uses ML Kit in any other way (another pod, or ML Kit pods declared in the Podfile): that
# code would fail to link on arm64 simulators. It does nothing when the Podfile sets
# `$RNMLKitTranslationSimulatorStub = false`. It hooks into CocoaPods through the private
# `Pod::Installer#run_podfile_post_install_hooks` (checked with CocoaPods 1.16). All files are edited in memory and
# checked before any is written; when an API is missing or a check fails, it warns and writes nothing.

# CocoaPods may evaluate the podspec more than once.
return if defined?(MLKitTranslationSimulatorStub)

module MLKitTranslationSimulatorStub
  POD_NAME = 'RNMLKitTranslation'
  # Pods of `GoogleMLKit/Translate` (pinned in the podspec). Update together with the ML Kit version.
  MLKIT_PODS = %w[GoogleMLKit MLKitCommon MLKitNaturalLanguage MLKitTranslate].freeze
  SIMULATOR = '[sdk=iphonesimulator*]'
  ARM64_SIMULATOR = "#{SIMULATOR}[arch=arm64]"
  EXCLUDED_ARCHS = "EXCLUDED_ARCHS#{SIMULATOR}"
  LINKER_FLAGS = 'OTHER_LDFLAGS'
  DEFINITIONS = 'GCC_PREPROCESSOR_DEFINITIONS'
  STUB_DEFINITION = 'RNMLKIT_TRANSLATION_SIMULATOR_STUB=1'
  MLKIT_LDFLAGS = 'RNMLKIT_TRANSLATION_MLKIT_LDFLAGS'
  STUB_DEFINITIONS = 'RNMLKIT_TRANSLATION_SIMULATOR_STUB_DEFINITIONS'
  LOG_PREFIX = '[react-native-mlkit-translation]'
  HOOK = :run_podfile_post_install_hooks

  # Runs after the Podfile's `post_install`, once CocoaPods has written the xcconfig files.
  module InstallerPatch
    private

    def run_podfile_post_install_hooks
      super
      skip = respond_to?(:installation_options, true) && installation_options.skip_pods_project_generation?
      MLKitTranslationSimulatorStub.apply_safely(self) unless skip
    end
  end

  # One xcconfig file, edited in place: untouched lines stay byte for byte and in order. For a key that appears more
  # than once, the last line wins, as in Xcode.
  class Xcconfig
    # A key is a name plus optional conditions such as `[sdk=iphonesimulator*][arch=arm64]`, which contain `=`.
    SETTING = /\A\s*([A-Za-z_][A-Za-z0-9_]*(?:\[[^\]]*\])*)\s*=\s*(.*)\z/

    attr_reader :path

    def initialize(path)
      @path = path
      @original = File.read(path)
      @lines = @original.lines(chomp: true)
    end

    def [](key)
      index = indexes(key).last
      index && @lines[index][SETTING, 2]
    end

    def []=(key, value)
      found = indexes(key)
      line = "#{key} = #{value}"
      if found.empty?
        @lines << line
      else
        @lines[found.last] = line
        found[0...-1].reverse_each { |index| @lines.delete_at(index) }
      end
    end

    def delete(key)
      indexes(key).reverse_each { |index| @lines.delete_at(index) }
    end

    def content
      text = @lines.join("\n")
      @original.end_with?("\n") ? "#{text}\n" : text
    end

    def changed?
      content != @original
    end

    private

    def indexes(key)
      @lines.each_index.select { |index| @lines[index][SETTING, 1] == key }
    end
  end

  module_function

  def install_patch
    return unless defined?(Pod::Installer)
    return if Pod::Installer.ancestors.include?(InstallerPatch)

    unless Pod::Installer.private_method_defined?(HOOK) || Pod::Installer.method_defined?(HOOK)
      Pod::UI.warn("#{LOG_PREFIX} This CocoaPods version has no `#{HOOK}`; arm64 simulator setup skipped.")
      return
    end
    Pod::Installer.prepend(InstallerPatch)
  end

  def apply_safely(installer)
    return if defined?($RNMLKitTranslationSimulatorStub) && $RNMLKitTranslationSimulatorStub == false

    apply(installer)
  rescue StandardError => e
    Pod::UI.warn("#{LOG_PREFIX} arm64 simulator setup skipped, no file changed: #{e.class}: #{e.message}")
  end

  def apply(installer)
    apps = []
    installer.aggregate_targets.each do |app|
      library = app.pod_targets.find { |target| target.pod_name == POD_NAME }
      next if library.nil?

      mlkit_targets = library.recursive_dependent_targets.select { |target| MLKIT_PODS.include?(target.pod_name) }
      others = other_mlkit_users(app, library, mlkit_targets)
      if others.empty?
        apps << [app, library, mlkit_targets]
      else
        Pod::UI.warn("#{LOG_PREFIX} #{app.label} also uses ML Kit through #{others.join(', ')}; " \
                     'arm64 simulator setup skipped for it.')
      end
    end
    return if apps.empty?

    libraries = apps.map { |_, library, _| library }.uniq
    mlkit_targets = apps.flat_map { |_, _, targets| targets }.uniq
    frameworks = mlkit_targets.flat_map { |target| target.file_accessors.flat_map(&:vendored_frameworks) }
                              .map { |path| File.basename(path.to_s, '.*') }
                              .uniq
                              .sort
    raise 'no ML Kit frameworks found' if frameworks.empty?

    app_files = apps.flat_map { |app, _, _| xcconfigs(app, required: true) }
    library_files = libraries.flat_map { |library| xcconfigs(library, required: true) }
    mlkit_files = mlkit_targets.flat_map { |target| xcconfigs(target, required: false) }

    app_files.each do |file|
      remove_arm64_exclusion(file)
      flags = file[LINKER_FLAGS]
      next if flags.nil?

      file[LINKER_FLAGS] = with_reference(without_frameworks(flags, frameworks), MLKIT_LDFLAGS)
      file[MLKIT_LDFLAGS] = frameworks.map { |name| %(-framework "#{name}") }.join(' ')
      file["#{MLKIT_LDFLAGS}#{ARM64_SIMULATOR}"] = ''
    end
    mlkit_files.each { |file| remove_arm64_exclusion(file) }
    library_files.each do |file|
      file[DEFINITIONS] = with_reference(file[DEFINITIONS] || '$(inherited)', STUB_DEFINITIONS)
      file["#{STUB_DEFINITIONS}#{ARM64_SIMULATOR}"] = STUB_DEFINITION
    end

    check(app_files, library_files, frameworks)
    (app_files + mlkit_files + library_files).select(&:changed?).each { |file| File.write(file.path, file.content) }

    Pod::UI.puts("#{LOG_PREFIX} arm64 iOS Simulator builds of #{apps.map { |app, _, _| app.label }.join(', ')} " \
                 "leave out #{frameworks.join(', ')}; native calls there reject UNSUPPORTED_ON_SIMULATOR.")
  end

  # Names of what makes `app` use ML Kit outside this library: other pods that depend directly on its ML Kit pods or
  # are ML Kit pods themselves, and ML Kit pods declared in the Podfile (for example `pod 'GoogleMLKit/Translate'`).
  # Direct dependencies only: a pod that depends on this library reaches its ML Kit pods without using ML Kit itself.
  def other_mlkit_users(app, library, mlkit_targets)
    pods = (app.pod_targets - [library] - mlkit_targets).select do |target|
      target.pod_name.start_with?('MLKit') || (target.dependent_targets & mlkit_targets).any?
    end
    declared = Array(app.target_definition&.dependencies).map(&:root_name).select do |name|
      MLKIT_PODS.include?(name) || name.start_with?('MLKit')
    end
    (pods.map(&:pod_name) + declared.map { |name| "Podfile `pod '#{name}'`" }).uniq
  end

  # The xcconfig files of `target`, listed without glob patterns (paths may contain `[` or `]`).
  def xcconfigs(target, required:)
    dir = target.support_files_dir.to_s
    names = Dir.exist?(dir) ? Dir.children(dir).select { |name| name.end_with?('.xcconfig') }.sort : []
    raise "#{target.label}: no xcconfig file in #{dir}" if required && names.empty?

    names.map { |name| Xcconfig.new(File.join(dir, name)) }
  end

  def remove_arm64_exclusion(file)
    value = file[EXCLUDED_ARCHS]
    return if value.nil?

    archs = value.split
    return unless archs.include?('arm64')

    archs.delete('arm64')
    archs.empty? ? file.delete(EXCLUDED_ARCHS) : file[EXCLUDED_ARCHS] = archs.join(' ')
  end

  def framework_flag(name)
    /(?:\A|\s+)-framework\s+"?#{Regexp.escape(name)}"?(?=\s|\z)/
  end

  def without_frameworks(flags, names)
    names.reduce(flags) { |result, name| result.gsub(framework_flag(name), '') }.strip
  end

  # `value` followed by `$(setting)`, once.
  def with_reference(value, setting)
    reference = "$(#{setting})"
    value.split.include?(reference) ? value : "#{value} #{reference}"
  end

  # Checks the final state, whether this run or an earlier one made it. Every app no longer excludes arm64 on simulators
  # and links ML Kit only through MLKIT_LDFLAGS, which lists every ML Kit framework except on arm64 simulators. The
  # library defines the stub only on arm64 simulators.
  def check(app_files, library_files, frameworks)
    links_mlkit = ->(flags) { frameworks.any? { |name| flags.to_s.match?(framework_flag(name)) } }
    app_files.each do |file|
      raise "#{file.path} still excludes arm64 on simulators" if file[EXCLUDED_ARCHS].to_s.split.include?('arm64')

      flags = file[LINKER_FLAGS]
      next if flags.nil?

      unless !links_mlkit.call(flags) && flags.split.include?("$(#{MLKIT_LDFLAGS})")
        raise "#{file.path}: #{LINKER_FLAGS} must link ML Kit only through $(#{MLKIT_LDFLAGS})"
      end
      device = file[MLKIT_LDFLAGS].to_s
      unless frameworks.all? { |name| device.match?(framework_flag(name)) }
        raise "#{file.path}: #{MLKIT_LDFLAGS} does not list every ML Kit framework"
      end
      simulator = file["#{MLKIT_LDFLAGS}#{ARM64_SIMULATOR}"]
      raise "#{file.path} still links ML Kit on arm64 simulators" if simulator.nil? || links_mlkit.call(simulator)
    end
    library_files.each do |file|
      unless file[DEFINITIONS].to_s.split.include?("$(#{STUB_DEFINITIONS})") &&
             file["#{STUB_DEFINITIONS}#{ARM64_SIMULATOR}"].to_s.split.include?(STUB_DEFINITION)
        raise "#{file.path} lacks #{STUB_DEFINITION} on arm64 simulators"
      end
      if file[STUB_DEFINITIONS].to_s.include?(STUB_DEFINITION)
        raise "#{file.path} defines #{STUB_DEFINITION} outside arm64 simulators"
      end
    end
  end
end

MLKitTranslationSimulatorStub.install_patch
