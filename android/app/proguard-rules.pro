# Rules for JNA and the UniFFI bindings come from :core (consumer-rules.pro).
# The same with WorkManager's InputMerger, which every Glance widget update passes through (without it
# the widgets show their loading spinner for ever), and with the action behind the Month widget's
# buttons. Both libraries keep the class but not its constructor, which R8 has asked for since AGP 9.
-keep class * extends androidx.work.InputMerger { <init>(); }
-keep class * implements androidx.glance.appwidget.action.ActionCallback { <init>(); }
# Glance finds a widget's places on the Home Screen by its class. R8 made one class of Today and both
# Coming up widgets: each redraw (at midnight, after every change) then put Today into all three.
-keep class * extends androidx.glance.appwidget.GlanceAppWidget
