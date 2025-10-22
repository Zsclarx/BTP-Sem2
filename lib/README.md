Mobile Embedder integration helper
=================================

This folder contains a self-contained Android native MethodChannel plugin and Flutter Dart wrapper examples to integrate the existing Java MiniLM TFLite embedding implementation into a Flutter app.

What is provided
- Java plugin files (under `android/src/main/java/...`) that expose a MethodChannel `pdf_semantic_app/embedder` with methods `embed` and `compare`.
- A copy of `MiniLMEmbeddingModel.java` and `BertTokenizer.java` adapted to run in the plugin.
- Flutter example Dart wrappers in `lib/` (`embedder_native.dart`, `pdf_indexer.dart`, `main.dart`, `objectbox_model.dart`, `utils.dart`).

How to use
1. Create or open your Flutter project (if you haven't already run `flutter create <app>`).
2. Copy the Java files from `mobile_embedder/android/src/main/java/com/hissain/androidsemanticsearch/` into your Flutter project's `android/app/src/main/java/<your_package>/` (adjust package name if necessary). Keep the package path unchanged or update package declarations accordingly.
3. Copy the `minilm_l6_v2.tflite` and `bert_uncased_vocab.txt` files into your Flutter project's Android assets folder: `android/app/src/main/assets/`.
4. Add the TensorFlow Lite dependency to `android/app/build.gradle`:

   dependencies {
       implementation 'org.tensorflow:tensorflow-lite:2.8.0'
   }

5. Register the plugin in your `MainActivity` (Kotlin/Java) by calling `FlutterEmbedderPlugin.registerWith(flutterEngine, getApplicationContext());` in `configureFlutterEngine` or equivalent.
6. Copy the Dart files from `mobile_embedder/lib/` into your Flutter app's `lib/` and import `embedder_native.dart` where needed. The Dart wrapper calls the `pdf_semantic_app/embedder` channel.
7. Build and run the Flutter app on Android. See the example `mobile_embedder/lib/main.dart` for usage.

Notes
- This helper is Android-only (native plugin). For iOS you would need to implement a corresponding native plugin.
- For production consider loading the model asynchronously, adding a better lifecycle management and using GPU delegates if required.
