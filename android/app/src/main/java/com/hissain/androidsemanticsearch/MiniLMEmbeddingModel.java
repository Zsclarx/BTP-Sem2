package com.hissain.androidsemanticsearch;

import android.content.Context;
import android.content.res.AssetFileDescriptor;

import java.io.FileInputStream;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.MappedByteBuffer;
import java.nio.channels.FileChannel;
import java.util.HashMap;
import java.util.Map;

import org.tensorflow.lite.Interpreter;

public class MiniLMEmbeddingModel {
    private static final int MAX_SEQ_LENGTH = 128;
    private static final int EMBEDDING_DIM = 384; // MiniLM L6 embedding dimension

    private final Interpreter interpreter;
    private final BertTokenizer tokenizer;

    public MiniLMEmbeddingModel(Context context) throws IOException {
        interpreter = new Interpreter(loadModelFile(context, "minilm_l6_v2.tflite"));
        tokenizer = new BertTokenizer(context);
    }

    // Expose tokenizer helpers for debugging
    public int[] tokenizeIds(String text) {
        return tokenizer.tokenize(text, MAX_SEQ_LENGTH);
    }

    public String[] tokenizeStrings(String text) {
        return tokenizer.tokens(text, MAX_SEQ_LENGTH);
    }

    public float[] generateEmbedding(String text) throws IOException {
        int[] inputIds = tokenizer.tokenize(text, MAX_SEQ_LENGTH);
        int[] attentionMask = new int[MAX_SEQ_LENGTH];
        for (int i = 0; i < MAX_SEQ_LENGTH; i++) {
            attentionMask[i] = inputIds[i] != 0 ? 1 : 0;
        }

        ByteBuffer inputIdsBuffer = ByteBuffer.allocateDirect(MAX_SEQ_LENGTH * 4);
        inputIdsBuffer.order(ByteOrder.nativeOrder());
        ByteBuffer attentionMaskBuffer = ByteBuffer.allocateDirect(MAX_SEQ_LENGTH * 4);
        attentionMaskBuffer.order(ByteOrder.nativeOrder());

        for (int i = 0; i < MAX_SEQ_LENGTH; i++) {
            inputIdsBuffer.putInt(inputIds[i]);
            attentionMaskBuffer.putInt(attentionMask[i]);
        }

        inputIdsBuffer.rewind();
        attentionMaskBuffer.rewind();

        ByteBuffer outputBuffer = ByteBuffer.allocateDirect(EMBEDDING_DIM * 4);
        outputBuffer.order(ByteOrder.nativeOrder());

        Object[] inputs = new Object[]{inputIdsBuffer, attentionMaskBuffer};
        Map<Integer, Object> outputs = new HashMap<>();
        outputs.put(0, outputBuffer);

        interpreter.runForMultipleInputsOutputs(inputs, outputs);

        outputBuffer.rewind();
        float[] embeddings = new float[EMBEDDING_DIM];
        for (int i = 0; i < EMBEDDING_DIM; i++) {
            embeddings[i] = outputBuffer.getFloat();
        }

        return embeddings;
    }

    private MappedByteBuffer loadModelFile(Context context, String modelFileName) throws IOException {
        AssetFileDescriptor fileDescriptor = context.getAssets().openFd(modelFileName);
        FileInputStream inputStream = new FileInputStream(fileDescriptor.getFileDescriptor());
        FileChannel fileChannel = inputStream.getChannel();
        long startOffset = fileDescriptor.getStartOffset();
        long declaredLength = fileDescriptor.getDeclaredLength();
        return fileChannel.map(FileChannel.MapMode.READ_ONLY, startOffset, declaredLength);
    }
}
