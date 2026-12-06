# iOS launch images

[LaunchScreen.storyboard](../../Base.lproj/LaunchScreen.storyboard) centers this asset on a dark
background before Flutter renders. [Contents.json](Contents.json) declares the 1x, 2x and 3x PNGs. The
branded animation that follows belongs to [AppOpening](../../../../lib/app/app_opening.dart).

When the mark changes, replace the three launch PNGs at the scales in the asset catalog and check the
centering and transition on a cold launch. Background color and placement are set by the storyboard.
