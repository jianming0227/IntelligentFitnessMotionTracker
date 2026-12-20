-- Phase times per 3D clip, for the step-by-step player on the Learn intro page.
-- Adds only the "segments" key to each tutorial; everything else is kept.
-- Same values as assets/data/exercises.json.

update public.exercises
set tutorial = jsonb_set(tutorial, '{segments}', '[
  {"name": "Stand tall", "start": 0.0, "end": 1.367},
  {"name": "Sit down", "start": 1.367, "end": 3.167},
  {"name": "Hold low", "start": 3.167, "end": 3.967},
  {"name": "Stand up", "start": 3.967, "end": 5.767}
]'::jsonb)
where id = 'squat';

update public.exercises
set tutorial = jsonb_set(tutorial, '{segments}', '[
  {"name": "Arms straight", "start": 0.0, "end": 1.367},
  {"name": "Curl up", "start": 1.367, "end": 2.967},
  {"name": "Squeeze", "start": 2.967, "end": 3.567},
  {"name": "Lower slowly", "start": 3.567, "end": 5.567}
]'::jsonb)
where id = 'bicep_curl';

update public.exercises
set tutorial = jsonb_set(tutorial, '{segments}', '[
  {"name": "Feet together", "start": 0.0, "end": 1.367},
  {"name": "Step forward", "start": 1.367, "end": 2.367},
  {"name": "Lower knee", "start": 2.367, "end": 4.167},
  {"name": "Hold low", "start": 4.167, "end": 4.767},
  {"name": "Push up", "start": 4.767, "end": 6.567},
  {"name": "Step back", "start": 6.567, "end": 7.567}
]'::jsonb)
where id = 'lunge';

update public.exercises
set tutorial = jsonb_set(tutorial, '{segments}', '[
  {"name": "Dumbbells down", "start": 0.0, "end": 1.367},
  {"name": "Lift to shoulders", "start": 1.367, "end": 2.367},
  {"name": "Press up", "start": 2.367, "end": 3.767},
  {"name": "Hold top", "start": 3.767, "end": 4.167},
  {"name": "Lower to shoulders", "start": 4.167, "end": 6.167},
  {"name": "Arms down", "start": 6.167, "end": 7.167}
]'::jsonb)
where id = 'shoulder_press';

update public.exercises
set tutorial = jsonb_set(tutorial, '{segments}', '[
  {"name": "Arms down", "start": 0.0, "end": 1.367},
  {"name": "Raise sideways", "start": 1.367, "end": 2.767},
  {"name": "Hold high", "start": 2.767, "end": 3.167},
  {"name": "Lower slowly", "start": 3.167, "end": 5.167}
]'::jsonb)
where id = 'lateral_raise';
