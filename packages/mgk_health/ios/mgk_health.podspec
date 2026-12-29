# For a build with Swift Package Manager turned off. With it on, Flutter uses
# mgk_health/Package.swift. Both build the same sources.
Pod::Spec.new do |s|
  s.name             = 'mgk_health'
  s.version          = '0.1.0'
  s.summary          = 'Heart rate and energy beside a workout, for the MGKCodes fitness suite.'
  s.homepage         = 'https://mgkfitness.mgkcodes.com'
  s.license          = { :type => 'AGPL-3.0', :file => '../../../LICENSE' }
  s.author           = { 'MGKCodes' => 'hello@mgkcodes.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'mgk_health/Sources/mgk_health/**/*.swift'
  s.dependency 'Flutter'
  s.frameworks       = 'HealthKit'
  s.platform         = :ios, '15.0'
  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version    = '5.0'
end
