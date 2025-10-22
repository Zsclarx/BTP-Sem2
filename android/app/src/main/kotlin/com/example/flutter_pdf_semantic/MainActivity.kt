package com.example.flutter_pdf_semantic

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import com.hissain.androidsemanticsearch.FlutterEmbedderPlugin

class MainActivity : FlutterActivity() {
	override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
		super.configureFlutterEngine(flutterEngine)
		FlutterEmbedderPlugin.registerWith(flutterEngine, this)
	}
}
