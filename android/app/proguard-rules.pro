# ML Kit finds its parts by name and creates them without arguments. Shrinking
# the app would drop those constructors, and the translator would never start.
-keep class * implements com.google.firebase.components.ComponentRegistrar {
    void <init>();
}

# The photo plugin can also read Devanagari, which the app leaves out.
-dontwarn com.google.mlkit.vision.text.devanagari.**
