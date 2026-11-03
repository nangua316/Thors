# frozen_string_literal: true
# Migrate Thor from CocoaPods to Swift Package Manager
require "xcodeproj"

PROJECT_PATH = "Thor.xcodeproj"
project = Xcodeproj::Project.open(PROJECT_PATH)
target = project.targets.find { |t| t.name == "Thor" }
raise "target Thor not found" unless target

# 1. Detach CocoaPods xcconfigs
target.build_configurations.each do |config|
  base = config.base_configuration_reference
  if base && base.name.to_s.include?("Pods")
    puts "detach xcconfig: #{base.name}"
    config.base_configuration_reference = nil
  end
end

# 2. Remove [CP] build phases
target.build_phases.delete_if do |phase|
  name = phase.respond_to?(:name) ? phase.name.to_s : ""
  if name.include?("[CP]")
    puts "remove phase: #{name}"
    phase.remove_from_project
    true
  else
    false
  end
end

# 3. Remove Pods framework from link phase
target.frameworks_build_phase.files.delete_if do |file|
  name = file.display_name.to_s
  if name.include?("Pods")
    puts "remove framework: #{name}"
    file.remove_from_project
    true
  else
    false
  end
end

# 4. Remove Pods group
project.groups.each do |group|
  next unless group.name.to_s == "Pods" || group.display_name.to_s == "Pods"
  puts "remove group: Pods"
  group.remove_from_project
end

# 5. Add SPM packages
def add_spm_package(project, target, url, requirement, product_name)
  pkg = project.root_object.package_references.find do |ref|
    ref.repositoryURL.to_s == url
  end
  unless pkg
    pkg = project.new(Xcodeproj::Project::Object::XCRemoteSwiftPackageReference)
    pkg.repositoryURL = url
    pkg.requirement = requirement
    project.root_object.package_references << pkg
    puts "add package: #{url}"
  end

  dep = target.package_product_dependencies.find do |d|
    d.product_name == product_name && d.package == pkg
  end
  unless dep
    dep = project.new(Xcodeproj::Project::Object::XCSwiftPackageProductDependency)
    dep.product_name = product_name
    dep.package = pkg
    target.package_product_dependencies << dep
  end

  already_linked = target.frameworks_build_phase.files_references.any? do |ref|
    ref&.display_name.to_s == product_name
  end
  unless already_linked
    build_file = project.new(Xcodeproj::Project::Object::PBXBuildFile)
    build_file.product_ref = dep
    target.frameworks_build_phase.files << build_file
    puts "link product: #{product_name}"
  end
end

add_spm_package(
  project, target,
  "https://github.com/shpakovski/MASShortcut.git",
  { kind: :up_to_next_major_version, minimum_version: "2.4.0" },
  "MASShortcut"
)

add_spm_package(
  project, target,
  "https://github.com/sparkle-project/Sparkle.git",
  { kind: :up_to_next_major_version, minimum_version: "2.5.0" },
  "Sparkle"
)

project.save
puts "project saved."
