package com.cashew.support;

import org.yaml.snakeyaml.LoaderOptions;
import org.yaml.snakeyaml.Yaml;
import tools.jackson.databind.JsonNode;

import java.io.IOException;
import java.io.InputStream;
import java.math.BigDecimal;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Collection;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.regex.Pattern;

import static org.assertj.core.api.Assertions.fail;

/**
 * Validates actual HTTP JSON responses directly against docs/contracts/openapi.yaml
 * (OpenAPI 3.1.0 component schemas) to guarantee zero wire-format drift.
 */
public final class OpenApiSchemaValidator {

    private static final Map<String, Object> OPENAPI_ROOT = loadOpenApiSpec();

    private OpenApiSchemaValidator() {
    }

    @SuppressWarnings("unchecked")
    private static Map<String, Object> loadOpenApiSpec() {
        Path specPath = Path.of("..", "docs", "contracts", "openapi.yaml").toAbsolutePath().normalize();
        if (!Files.exists(specPath)) {
            throw new IllegalStateException("OpenAPI spec not found at: " + specPath);
        }
        LoaderOptions options = new LoaderOptions();
        options.setCodePointLimit(10 * 1024 * 1024);
        Yaml yaml = new Yaml(options);
        try (InputStream is = Files.newInputStream(specPath)) {
            return (Map<String, Object>) yaml.load(is);
        } catch (IOException e) {
            throw new IllegalStateException("Failed to load OpenAPI spec from " + specPath, e);
        }
    }

    public static void assertMatchesSchema(JsonNode value, String schemaName) {
        Map<String, Object> schema = resolveRef("#/components/schemas/" + schemaName);
        List<String> errors = new ArrayList<>();
        validate(value, schema, "$(" + schemaName + ")", errors);
        if (!errors.isEmpty()) {
            fail("JSON did not conform to OpenAPI schema '" + schemaName + "':\n - "
                    + String.join("\n - ", errors) + "\nActual JSON:\n" + value.toPrettyString());
        }
    }

    @SuppressWarnings("unchecked")
    private static Map<String, Object> resolveRef(String ref) {
        if (!ref.startsWith("#/")) {
            throw new IllegalArgumentException("Unsupported external $ref: " + ref);
        }
        Object cur = OPENAPI_ROOT;
        for (String part : ref.substring(2).split("/")) {
            String key = part.replace("~1", "/").replace("~0", "~");
            if (!(cur instanceof Map<?, ?> map) || !map.containsKey(key)) {
                throw new IllegalArgumentException("Unresolved OpenAPI $ref: " + ref);
            }
            cur = map.get(key);
        }
        return (Map<String, Object>) cur;
    }

    @SuppressWarnings("unchecked")
    private static void validate(JsonNode value, Map<String, Object> schema, String path, List<String> errors) {
        if (schema.containsKey("$ref")) {
            validate(value, resolveRef((String) schema.get("$ref")), path, errors);
            return;
        }

        if (schema.containsKey("oneOf")) {
            List<Map<String, Object>> branches = (List<Map<String, Object>>) schema.get("oneOf");
            int matches = 0;
            for (Map<String, Object> branch : branches) {
                List<String> branchErrors = new ArrayList<>();
                validate(value, branch, path, branchErrors);
                if (branchErrors.isEmpty()) {
                    matches++;
                }
            }
            if (matches != 1) {
                errors.add(path + ": expected value to match exactly 1 oneOf branch, matched " + matches
                        + " (value=" + value + ")");
            }
            return;
        }

        Object typeSpec = schema.get("type");
        if (typeSpec != null) {
            List<String> allowedTypes = typeSpec instanceof Collection<?> c
                    ? c.stream().map(Object::toString).toList()
                    : List.of(typeSpec.toString());
            if (value == null || value.isNull()) {
                if (!allowedTypes.contains("null")) {
                    errors.add(path + ": expected type " + allowedTypes + " but was null");
                }
                return;
            }
            String actualType = jsonType(value);
            boolean typeOk = allowedTypes.contains(actualType)
                    || ("integer".equals(actualType) && allowedTypes.contains("number"));
            if (!typeOk) {
                errors.add(path + ": expected type " + allowedTypes + " but was " + actualType + " (" + value + ")");
                return;
            }
        } else if (value == null || value.isNull()) {
            return;
        }

        if (schema.containsKey("enum")) {
            List<Object> allowed = (List<Object>) schema.get("enum");
            Object scalar = value.isString() ? value.stringValue()
                    : value.isBoolean() ? value.booleanValue()
                    : value.isNumber() ? value.numberValue()
                    : value.toString();
            if (!allowed.contains(scalar)) {
                errors.add(path + ": value " + scalar + " not in enum " + allowed);
            }
        }

        if (value.isString()) {
            String str = value.stringValue();
            if (schema.containsKey("minLength")) {
                int min = ((Number) schema.get("minLength")).intValue();
                if (str.length() < min) {
                    errors.add(path + ": string length " + str.length() + " < minLength " + min);
                }
            }
            if (schema.containsKey("maxLength")) {
                int max = ((Number) schema.get("maxLength")).intValue();
                if (str.length() > max) {
                    errors.add(path + ": string length " + str.length() + " > maxLength " + max);
                }
            }
            if (schema.containsKey("pattern")) {
                String pattern = (String) schema.get("pattern");
                if (!Pattern.compile(pattern).matcher(str).matches()) {
                    errors.add(path + ": string '" + str + "' does not match pattern /" + pattern + "/");
                }
            }
        }

        if (value.isNumber()) {
            BigDecimal num = value.decimalValue();
            if (schema.containsKey("minimum")) {
                BigDecimal min = new BigDecimal(schema.get("minimum").toString());
                if (num.compareTo(min) < 0) {
                    errors.add(path + ": number " + num + " < minimum " + min);
                }
            }
            if (schema.containsKey("maximum")) {
                BigDecimal max = new BigDecimal(schema.get("maximum").toString());
                if (num.compareTo(max) > 0) {
                    errors.add(path + ": number " + num + " > maximum " + max);
                }
            }
        }

        if (value.isObject()) {
            Map<String, Map<String, Object>> props = (Map<String, Map<String, Object>>) schema.get("properties");
            List<String> required = (List<String>) schema.get("required");
            if (required != null) {
                for (String req : required) {
                    if (!value.has(req)) {
                        errors.add(path + ": missing required property '" + req + "'");
                    }
                }
            }
            Object additionalProps = schema.get("additionalProperties");
            Set<String> declared = props != null ? props.keySet() : Set.of();
            Set<String> actualNames = new HashSet<>(value.propertyNames());
            for (String propName : actualNames) {
                JsonNode propVal = value.get(propName);
                if (props != null && props.containsKey(propName)) {
                    validate(propVal, props.get(propName), path + "." + propName, errors);
                } else if (Boolean.FALSE.equals(additionalProps)) {
                    errors.add(path + ": unexpected additional property '" + propName + "'");
                } else if (additionalProps instanceof Map<?, ?> addSchema) {
                    validate(propVal, (Map<String, Object>) addSchema, path + "." + propName, errors);
                }
            }
            if (declared.isEmpty() && Boolean.FALSE.equals(additionalProps) && !actualNames.isEmpty()) {
                errors.add(path + ": expected empty object");
            }
        }

        if (value.isArray()) {
            if (schema.containsKey("maxItems")) {
                int maxItems = ((Number) schema.get("maxItems")).intValue();
                if (value.size() > maxItems) {
                    errors.add(path + ": array size " + value.size() + " > maxItems " + maxItems);
                }
            }
            if (schema.containsKey("items")) {
                Map<String, Object> itemSchema = (Map<String, Object>) schema.get("items");
                for (int i = 0; i < value.size(); i++) {
                    validate(value.get(i), itemSchema, path + "[" + i + "]", errors);
                }
            }
        }
    }

    private static String jsonType(JsonNode node) {
        if (node.isNull()) return "null";
        if (node.isObject()) return "object";
        if (node.isArray()) return "array";
        if (node.isString()) return "string";
        if (node.isBoolean()) return "boolean";
        if (node.isIntegralNumber()) return "integer";
        if (node.isNumber()) return "number";
        return node.getNodeType().name().toLowerCase();
    }
}
