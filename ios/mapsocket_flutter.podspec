#
# CocoaPods spec for the Flutter plugin. Depends on the MapSocket pod 0.2.0, which is not on CocoaPods trunk (read-only
# since December 2026): the app's Podfile must take it from git (see README):
#
#   pod 'MapSocket', :git => 'https://github.com/mapsocket/mapsocket-ios.git', :tag => 'v0.2.0'
#
Pod::Spec.new do |s|
  s.name             = 'mapsocket_flutter'
  s.version          = '0.2.0'
  s.summary          = 'MapSocket for Flutter: location tracking, geofence events, trips, places and elevation.'
  s.description      = <<-DESC
Flutter plugin wrapping the MapSocket iOS SDK: background location tracking with battery-aware presets, geofence,
place, region and trip events, plus the context, place and geofence search, geofence checks, elevation and trip
endpoints.
                       DESC
  s.homepage         = 'https://mapsocket.com/docs/api/'
  s.license          = { :type => 'MIT', :file => '../LICENSE' }
  s.author           = { 'MapSocket' => 'hello@mapsocket.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'mapsocket_flutter/Sources/mapsocket_flutter/**/*.swift'
  s.resource_bundles = { 'mapsocket_flutter_privacy' => ['mapsocket_flutter/Sources/mapsocket_flutter/PrivacyInfo.xcprivacy'] }
  s.dependency 'Flutter'
  s.dependency 'MapSocket', '~> 0.2.0'
  s.platform = :ios, '15.0'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.9'
end
