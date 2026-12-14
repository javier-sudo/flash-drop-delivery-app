# flutter_local_notifications guarda los avisos programados con Gson. R8 borra
# la información de tipos genéricos y cancelar avisos falla con
# "TypeToken must be created with a type argument" (B4).
-keepattributes Signature
-keepattributes *Annotation*
-keep class com.google.gson.reflect.TypeToken
-keep class * extends com.google.gson.reflect.TypeToken
-keep public class * implements java.lang.reflect.Type
-keep class com.dexterous.** { *; }
