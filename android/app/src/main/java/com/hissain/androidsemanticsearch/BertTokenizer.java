package com.hissain.androidsemanticsearch;

import android.content.Context;

import java.io.BufferedReader;
import java.io.IOException;
import java.io.InputStreamReader;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

public class BertTokenizer {
    private static final String VOCAB_FILE = "bert_uncased_vocab.txt";
    private static final String UNK_TOKEN = "[UNK]";
    private static final String CLS_TOKEN = "[CLS]";
    private static final String SEP_TOKEN = "[SEP]";

    private final Map<String, Integer> vocabMap = new HashMap<>();

    public BertTokenizer(Context context) throws IOException {
        loadVocabulary(context);
    }

    private void loadVocabulary(Context context) throws IOException {
        BufferedReader reader = new BufferedReader(new InputStreamReader(
                context.getAssets().open(VOCAB_FILE)));
        String line;
        int index = 0;
        while ((line = reader.readLine()) != null) {
            vocabMap.put(line.trim(), index++);
        }
        reader.close();
    }

    public int[] tokenize(String text, int maxLength) {
        List<String> tokens = new ArrayList<>();
        tokens.add(CLS_TOKEN);

        // Basic split: keep alphanumeric runs and punctuation as separate tokens.
        String lowered = text.toLowerCase();
        String[] words = lowered.split("\\s+");
        for (String word : words) {
            if (tokens.size() >= maxLength - 1) {
                break;
            }

            // Further split word into letter/punctuation pieces to help WordPiece match
            // e.g., "play." -> [play, .]
            java.util.regex.Matcher m = java.util.regex.Pattern.compile("\\w+|[^\\w\\s]+").matcher(word);
            while (m.find()) {
                if (tokens.size() >= maxLength - 1) break;
                String piece = m.group();
                List<String> subTokens = wordpieceTokenize(piece);
                for (String st : subTokens) {
                    if (tokens.size() >= maxLength - 1) break;
                    tokens.add(st);
                }
            }
        }

        tokens.add(SEP_TOKEN);

        int[] ids = new int[maxLength];
        for (int i = 0; i < tokens.size() && i < maxLength; i++) {
            ids[i] = vocabMap.getOrDefault(tokens.get(i), vocabMap.get(UNK_TOKEN));
        }

        // remaining positions are left as 0 (already default)
        return ids;
    }

    /**
     * Return the token strings produced by this tokenizer (no padding).
     */
    public String[] tokens(String text, int maxLength) {
        List<String> tokens = new ArrayList<>();
        tokens.add(CLS_TOKEN);

        String lowered = text.toLowerCase();
        String[] words = lowered.split("\\s+");
        for (String word : words) {
            if (tokens.size() >= maxLength - 1) {
                break;
            }

            java.util.regex.Matcher m = java.util.regex.Pattern.compile("\\w+|[^\\w\\s]+").matcher(word);
            while (m.find()) {
                if (tokens.size() >= maxLength - 1) break;
                String piece = m.group();
                List<String> subTokens = wordpieceTokenize(piece);
                for (String st : subTokens) {
                    if (tokens.size() >= maxLength - 1) break;
                    tokens.add(st);
                }
            }
        }

        tokens.add(SEP_TOKEN);
        return tokens.toArray(new String[0]);
    }

    /**
     * Greedy WordPiece tokenization for a single token (no whitespace inside).
     * Returns a list of sub-tokens (may contain "##" prefixes). If nothing matches,
     * returns a single [UNK] token.
     */
    private List<String> wordpieceTokenize(String token) {
        List<String> output = new ArrayList<>();
        int len = token.length();
        int start = 0;
        while (start < len) {
            int end = len;
            String curSubstr = null;
            while (start < end) {
                String substr = token.substring(start, end);
                String candidate = (start == 0) ? substr : ("##" + substr);
                if (vocabMap.containsKey(candidate)) {
                    curSubstr = candidate;
                    break;
                }
                end -= 1;
            }
            if (curSubstr == null) {
                output.clear();
                output.add(UNK_TOKEN);
                return output;
            }
            output.add(curSubstr);
            start = end;
        }
        return output;
    }
}
