package app.youshiki;

import eu.kanade.tachiyomi.source.model.Filter;
import eu.kanade.tachiyomi.source.model.FilterList;
import kotlinx.serialization.json.Json;
import kotlinx.serialization.json.JsonArray;
import kotlinx.serialization.json.JsonElement;
import kotlinx.serialization.json.JsonObject;
import kotlinx.serialization.json.JsonPrimitive;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * Local check for the catalogue filter contract. No network, no extension, no engine runtime.
 *
 * <pre>
 * javac -encoding UTF-8 -cp Java/YoushikiEngine.jar -d /tmp/catalogue-check \
 *   tests/EngineCatalogueCheck.java
 * java -cp /tmp/catalogue-check:Java/YoushikiEngine.jar app.youshiki.EngineCatalogueCheck
 * </pre>
 *
 * <p>The class sits in {@code app.youshiki} because it drives the package-private filter
 * tree helpers of {@link Engine} with the real {@code Filter} model classes. It proves:
 * <ol>
 *   <li>The tree from a real FilterList round-trips back through applyFilterJson.
 *   <li>Typed states change: text, check, triState, select, sort and a group child.
 *   <li>Bad index, type, count, value bounds, missing sort flag and malformed JSON fail
 *       with an explicit IllegalArgumentException.
 * </ol>
 */
public final class EngineCatalogueCheck {
    private static final Json JSON = Json.Default;

    private EngineCatalogueCheck() {}

    public static void main(String[] args) {
        String tree = Engine.filterTreeJson(sample());
        JsonArray nodes = (JsonArray) JSON.parseToJsonElement(tree);
        check(nodes.size() == 8, "tree has 8 nodes, got " + nodes.size());
        for (int i = 0; i < nodes.size(); i++) {
            JsonObject node = (JsonObject) nodes.get(i);
            check(node.containsKey("index") && node.containsKey("type")
                    && node.containsKey("name") && node.containsKey("state")
                    && node.containsKey("values") && node.containsKey("children"),
                    "node " + i + " misses a contract field");
            check(string(node, "index").equals(Integer.toString(i)),
                    "node " + i + " index field");
        }
        check(string(nodes.get(0), "type").equals("header"), "node 0 type");
        check(((JsonObject) nodes.get(0)).get("state") instanceof kotlinx.serialization.json.JsonNull,
                "header state is null");
        check(string(nodes.get(5), "type").equals("select"), "node 5 type");
        check(((JsonArray) ((JsonObject) nodes.get(5)).get("values")).size() == 3, "select values");
        check(string(nodes.get(6), "type").equals("sort"), "node 6 type");
        check(string(nodes.get(7), "type").equals("group"), "node 7 type");
        check(((JsonArray) ((JsonObject) nodes.get(7)).get("children")).size() == 2, "group children");

        // Defaults round-trip unchanged.
        FilterList defaults = sample();
        Engine.applyFilterJson(defaults, tree);
        check(Engine.filterTreeJson(defaults).equals(tree), "a typed roundtrip preserves the source-owned defaults");

        // Typed changes apply. Each case starts from a fresh list because one tree sets
        // every node state at once.
        FilterList textList = sample();
        Engine.applyFilterJson(textList, changeField(tree, new int[]{2}, "state", "\"Naruto\""));
        check("Naruto".equals(((Filter.Text) textList.get(2)).getState()), "text state");

        FilterList checkList = sample();
        Engine.applyFilterJson(checkList, changeField(tree, new int[]{3}, "state", "false"));
        check(Boolean.FALSE.equals(((Filter.CheckBox) checkList.get(3)).getState()),
                "check state");

        FilterList triList = sample();
        Engine.applyFilterJson(triList, changeField(tree, new int[]{4}, "state", "2"));
        check(Integer.valueOf(2).equals(((Filter.TriState) triList.get(4)).getState()),
                "triState state");

        FilterList selectList = sample();
        Engine.applyFilterJson(selectList, changeField(tree, new int[]{5}, "state", "2"));
        check(Integer.valueOf(2).equals(((Filter.Select<?>) selectList.get(5)).getState()),
                "select state");

        FilterList sortList = sample();
        Engine.applyFilterJson(sortList,
                changeField(tree, new int[]{6}, "state", "{\"index\":1,\"ascending\":false}"));
        Filter.Sort.Selection selection = (Filter.Sort.Selection) sortList.get(6).getState();
        check(selection.getIndex() == 1 && !selection.getAscending(), "sort state");

        FilterList groupList = sample();
        Engine.applyFilterJson(groupList, changeField(tree, new int[]{7, 0}, "state", "true"));
        Object child = ((Filter.Group<?>) groupList.get(7)).getState().get(0);
        check(Boolean.TRUE.equals(((Filter<?>) child).getState()), "group child state");

        // An object envelope with the same array is accepted.
        Engine.applyFilterJson(sample(), "{\"filters\":" + tree + "}");

        // {} is the legacy "no filter input" value and must leave defaults alone.
        FilterList legacy = sample();
        check(!Engine.applyFilterJson(legacy, "{}"), "empty object reports no filter input");
        check(Integer.valueOf(1).equals(((Filter.Select<?>) legacy.get(5)).getState()),
                "empty object keeps defaults");

        // Boundary rejections.
        expectRejected(() -> Engine.applyFilterJson(sample(),
                changeField(tree, new int[]{5}, "state", "99")), "outside");
        expectRejected(() -> Engine.applyFilterJson(sample(),
                changeField(tree, new int[]{5}, "state", "\"one\"")), "integer");
        expectRejected(() -> Engine.applyFilterJson(sample(),
                changeField(tree, new int[]{4}, "state", "3")), "0, 1 or 2");
        expectRejected(() -> Engine.applyFilterJson(sample(),
                changeField(tree, new int[]{3}, "state", "\"yes\"")), "boolean");
        expectRejected(() -> Engine.applyFilterJson(sample(),
                changeField(tree, new int[]{6}, "state", "{\"index\":0}")), "ascending");
        expectRejected(() -> Engine.applyFilterJson(sample(),
                changeField(tree, new int[]{6}, "state", "{\"index\":9,\"ascending\":true}")),
                "outside");
        expectRejected(() -> Engine.applyFilterJson(sample(),
                changeField(tree, new int[]{0}, "state", "\"x\"")), "takes no state");
        expectRejected(() -> Engine.applyFilterJson(sample(),
                changeField(tree, new int[]{0}, "index", "3")), "request says 3");
        expectRejected(() -> Engine.applyFilterJson(sample(),
                changeField(tree, new int[]{3}, "type", "\"text\"")), "mismatched type");
        expectRejected(() -> Engine.applyFilterJson(sample(),
                changeField(tree, new int[]{0}, "name", "\"Other\"")), "is named");
        expectRejected(() -> Engine.applyFilterJson(sample(),
                changeField(tree, new int[]{5}, "values", "[\"All\"]")), "values");

        List<JsonElement> fewer = new ArrayList<>(nodes.subList(0, nodes.size() - 1));
        expectRejected(() -> Engine.applyFilterJson(sample(), new JsonArray(fewer).toString()),
                "count mismatch");
        expectRejected(() -> Engine.applyFilterJson(sample(), "{"), "not valid JSON");
        expectRejected(() -> Engine.applyFilterJson(sample(), "{\"wrong\":[]}"),
                "array returned by filters");
        expectRejected(() -> Engine.applyFilterJson(sample(), "[]"), "count mismatch");

        System.out.println("EngineCatalogueCheck ok");
    }

    /** Real model classes, the same shapes an extension builds. */
    private static FilterList sample() {
        List<Filter<?>> group = new ArrayList<>();
        group.add(new Filter.CheckBox("Completed", false) {});
        group.add(new Filter.TriState("Read", 1) {});
        List<Filter<?>> filters = new ArrayList<>();
        filters.add(new Filter.Header("Filters"));
        filters.add(new Filter.Separator());
        filters.add(new Filter.Text("Title", "default") {});
        filters.add(new Filter.CheckBox("Favorite", true) {});
        filters.add(new Filter.TriState("Downloaded", 0) {});
        filters.add(new Filter.Select<String>("Genre",
                new String[]{"All", "Action", "Comedy"}, 1) {});
        filters.add(new Filter.Sort("Sort", new String[]{"Popular", "New"},
                new Filter.Sort.Selection(0, true)) {});
        filters.add(new Filter.Group<Filter<?>>("More", group) {});
        return new FilterList(filters);
    }

    /** Rewrites one field of one node in the tree text, for the invalid-input cases. */
    private static String changeField(String tree, int[] path, String field, String value) {
        JsonArray root = (JsonArray) JSON.parseToJsonElement(tree);
        return rewrite(root, path, 0, field, value).toString();
    }

    private static JsonArray rewrite(JsonArray nodes, int[] path, int depth, String field,
                                     String value) {
        List<JsonElement> copy = new ArrayList<>(nodes);
        int index = path[depth];
        JsonObject node = (JsonObject) copy.get(index);
        Map<String, JsonElement> fields = new LinkedHashMap<>(node);
        if (depth == path.length - 1) {
            fields.put(field, JSON.parseToJsonElement(value));
        } else {
            fields.put("children",
                    rewrite((JsonArray) fields.get("children"), path, depth + 1, field, value));
        }
        copy.set(index, new JsonObject(fields));
        return new JsonArray(copy);
    }

    private static String string(JsonElement node, String key) {
        JsonElement value = ((JsonObject) node).get(key);
        return value instanceof JsonPrimitive primitive ? primitive.getContent() : "";
    }

    private static void expectRejected(Runnable action, String needle) {
        try {
            action.run();
        } catch (IllegalArgumentException error) {
            return;
        }
        throw new AssertionError("invalid filters were accepted: " + needle);
    }

    private static void check(boolean condition, String message) {
        if (!condition) {
            throw new AssertionError(message);
        }
    }
}
