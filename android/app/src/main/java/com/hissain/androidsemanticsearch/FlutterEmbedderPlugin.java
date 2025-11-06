package com.hissain.androidsemanticsearch;

import android.content.Context;

import androidx.annotation.NonNull;

import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

import java.io.IOException;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.HashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.Arrays;
import java.util.Collections;

/**
 * Minimal MethodChannel plugin exposing embedding generation and comparison.
 */
public class FlutterEmbedderPlugin {
    private static final String CHANNEL = "pdf_semantic_app/embedder";

    private final MethodChannel channel;
    private final MiniLMEmbeddingModel model;
    private final ExecutorService executor = Executors.newSingleThreadExecutor();

    private FlutterEmbedderPlugin(@NonNull FlutterEngine engine, @NonNull Context context) throws IOException {
        model = new MiniLMEmbeddingModel(context);
        channel = new MethodChannel(engine.getDartExecutor().getBinaryMessenger(), CHANNEL);
        channel.setMethodCallHandler(this::onMethodCall);
    }

    public static void registerWith(@NonNull FlutterEngine engine, @NonNull Context context) {
        try {
            new FlutterEmbedderPlugin(engine, context);
        } catch (IOException e) {
            throw new RuntimeException("Failed to initialize MiniLMEmbeddingModel: " + e.getMessage(), e);
        }
    }

    private void onMethodCall(MethodCall call, MethodChannel.Result result) {
        switch (call.method) {
            case "embed":
                final String text = call.argument("text");
                if (text == null) {
                    result.error("INVALID_ARGUMENT", "text is required", null);
                    return;
                }
                executor.submit(() -> {
                    try {
                        float[] emb = model.generateEmbedding(text);
                        List<Double> out = new ArrayList<>(emb.length);
                        for (float v : emb) out.add((double) v);
                        result.success(out);
                    } catch (Exception e) {
                        result.error("INFERENCE_ERROR", e.getMessage(), null);
                    }
                });
                break;

            case "compare":
                final String a = call.argument("a");
                final String b = call.argument("b");
                if (a == null || b == null) {
                    result.error("INVALID_ARGUMENT", "a and b are required", null);
                    return;
                }
                executor.submit(() -> {
                    try {
                        float[] embA = model.generateEmbedding(a);
                        float[] embB = model.generateEmbedding(b);
                        double score = cosineSimilarity(embA, embB);
                        result.success(score);
                    } catch (Exception e) {
                        result.error("COMPARE_ERROR", e.getMessage(), null);
                    }
                });
                break;

            case "tokenize":
                final String txt = call.argument("text");
                if (txt == null) {
                    result.error("INVALID_ARGUMENT", "text is required", null);
                    return;
                }
                executor.submit(() -> {
                    try {
                        int[] ids = model.tokenizeIds(txt);
                        String[] toks = model.tokenizeStrings(txt);
                        List<Integer> idList = new ArrayList<>();
                        for (int v : ids) idList.add(v);
                        Map<String, Object> out = new HashMap<>();
                        out.put("ids", idList);
                        out.put("tokens", Arrays.asList(toks));
                        result.success(out);
                    } catch (Exception e) {
                        result.error("TOKENIZE_ERROR", e.getMessage(), null);
                    }
                });
                break;

            default:
                result.notImplemented();
        }
    }

    

    private double cosineSimilarity(float[] a, float[] b) {
        if (a == null || b == null) return 0.0;
        int len = Math.min(a.length, b.length);
        double dot = 0, na = 0, nb = 0;
        for (int i = 0; i < len; i++) {
            dot += a[i] * b[i];
            na += a[i] * a[i];
            nb += b[i] * b[i];
        }
        double denom = Math.sqrt(na) * Math.sqrt(nb);
        if (denom == 0) return 0.0;
        return dot / denom;
    }
}
