-- Winter break and spring semester dining hours.
--
-- Checked 2026-12-28 against:
--   https://www.wesleyan.edu/dining/Hours%20of%20Operation.html
--   https://www.wesleyan.edu/dining/Winter%20Session%20Meals.html
--   https://weswings.com/2026/12/18/closing-schedule-friday-december-18th/
--
-- 12/21/26–1/17/27: only Usdan Marketplace is open (11–1 and 5–7), closed
-- 12/24–25 and 12/31–1/1. "No other dining venues will be open."
-- Regular weekly hours resume with the spring meal plan on 1/18/27.
-- Valid through 3/4/27: spring break is 3/6–3/21/27 and its hours are not
-- published yet, so the app stops claiming open/closed before then.

update public.dining_locations set
  special_hours = special_hours || (
    select jsonb_object_agg(to_char(d, 'YYYY-MM-DD'), case
      when name = 'Usdan Marketplace'
       and to_char(d, 'YYYY-MM-DD') not in ('2026-12-24', '2026-12-25', '2026-12-31', '2027-01-01')
      then '[{"start":660,"end":780},{"start":1020,"end":1140}]'::jsonb
      else '[]'::jsonb end)
    from generate_series(timestamp '2026-12-21', timestamp '2027-01-17', interval '1 day') d),
  verified_on = '2026-12-28', valid_through = '2027-03-04'
where operator = 'bon_appetit';

-- WesWings and Red & Black closed for the semester on 12/18 at 2 PM. They have
-- not posted a reopening date, so nothing is claimed after winter break.
update public.dining_locations set
  special_hours = special_hours || (
    select jsonb_object_agg(to_char(d, 'YYYY-MM-DD'), '[]'::jsonb)
    from generate_series(timestamp '2026-12-19', timestamp '2027-01-17', interval '1 day') d),
  verified_on = '2026-12-28', valid_through = '2027-01-17'
where name in ('WesWings', 'Red & Black Café');

-- Listed as open seven days a week, 9–5.
update public.dining_locations set
  notes = 'Independent bagel shop. Meal plan points, Middletown Cash, and cards. Holiday hours may differ.',
  verified_on = '2026-12-28', valid_through = '2027-03-04'
where name = 'Cohen''s Bagels';
