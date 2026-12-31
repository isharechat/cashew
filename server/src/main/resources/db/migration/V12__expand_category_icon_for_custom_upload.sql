-- Cashew (钱小满) — V12: Support custom uploaded data-URI icons on categories
-- Built-in icon keys/emojis remain <= 64 chars; custom uploaded icons use compact
-- data:image/(png|jpeg|webp);base64,... URIs (<= 65536 chars).

ALTER TABLE categories
    ALTER COLUMN icon TYPE TEXT;

ALTER TABLE categories
    ADD CONSTRAINT chk_categories_icon_len
        CHECK (
            (icon LIKE 'data:image/%' AND length(icon) <= 65536)
            OR (icon NOT LIKE 'data:image/%' AND length(icon) <= 64)
        );
