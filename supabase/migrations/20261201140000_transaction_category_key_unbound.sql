-- Transactions in a category the server catalog does not list were refused.
--
-- THE DEFECT
-- `user_transactions.category_id` carried a FOREIGN KEY to `categories(key)`.
-- The app ships six built-in categories the catalog never had (smoking,
-- fitness, beauty, charity, pets, insurance), and a user-created category is
-- pushed under its own local key. Every such transaction failed the push with
-- 23503 (409), stayed on the device only, and dead-lettered after retries:
-- 34 refusals between 2026-11-30 and 2026-12-01.
--
-- THE FIX
-- 1. Drop the foreign key. Qirsh is local-first: the device owns the
--    classification and the server stores it. A key a reader does not know is
--    shown as `other` there until the category itself syncs, which is what the
--    pull already does. Nothing on the server joins on this key.
-- 2. Add the six missing built-in categories, so reports and other devices
--    name them correctly. ON CONFLICT keeps this re-runnable.
--
-- Dead-lettered rows go up again on the user's Retry; no app update is needed.

BEGIN;

ALTER TABLE public.user_transactions
  DROP CONSTRAINT IF EXISTS fk_user_transactions_category;

INSERT INTO public.categories (key, name_ar, name_en, icon, color_hex, type, sort_order, is_system)
VALUES
  ('smoking',   'تدخين',         'Smoking',       'cigarette',       '#78909C', 'expense', 20, true),
  ('fitness',   'لياقة ورياضة',  'Fitness',       'dumbbell',        '#26A69A', 'expense', 21, true),
  ('beauty',    'عناية شخصية',   'Personal care', 'scissors',        '#EC407A', 'expense', 22, true),
  ('charity',   'تبرعات',        'Charity',       'heart-handshake', '#5C6BC0', 'expense', 23, true),
  ('pets',      'حيوانات أليفة', 'Pets',          'dog',             '#8D6E63', 'expense', 24, true),
  ('insurance', 'تأمين',         'Insurance',     'shield-check',    '#455A64', 'expense', 25, true)
ON CONFLICT (key) DO NOTHING;

COMMIT;
