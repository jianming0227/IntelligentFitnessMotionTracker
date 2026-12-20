-- Lunge and shoulder press clips rebuilt to start and end at rest
-- (lunge: steps forward from standing and back; press: lifts the dumbbells
-- from the sides to the shoulders and lowers them again). Longer loops, cues
-- moved to the new phases, lunge camera pulled back to fit the standing start.
-- Same values as assets/data/exercises.json.

update public.exercises set tutorial = '{
  "model": "assets/models/lunge.glb",
  "poster": "assets/tutorials/lunge_poster.png",
  "animation": "Lunge",
  "loopSeconds": 7.57,
  "heroOrbit": "-65deg 78deg 6m",
  "heroTarget": "0m 0.85m -0.25m",
  "heroFieldOfView": "30deg",
  "fullOrbit": "-65deg 78deg auto",
  "fullTarget": "auto auto auto",
  "cues": [
    {"at": 0.2, "text": "Target muscles: quads and glutes"},
    {"at": 1.4, "text": "Step forward, then lower straight down"},
    {"at": 3.4, "text": "Front knee stays over the ankle"},
    {"at": 4.8, "text": "Push up, then step back to stand"}
  ]
}'::jsonb
where id = 'lunge';

update public.exercises set tutorial = '{
  "model": "assets/models/shoulder_press.glb",
  "poster": "assets/tutorials/shoulder_press_poster.png",
  "animation": "ShoulderPress",
  "loopSeconds": 7.17,
  "heroOrbit": "-30deg 80deg 3.6m",
  "heroTarget": "0m 1.2m 0m",
  "heroFieldOfView": "30deg",
  "fullOrbit": "-30deg 80deg auto",
  "fullTarget": "auto auto auto",
  "cues": [
    {"at": 0.2, "text": "Target muscle: shoulders"},
    {"at": 1.4, "text": "Lift the dumbbells to your shoulders"},
    {"at": 2.4, "text": "Press straight up, core tight"},
    {"at": 4.2, "text": "Lower to shoulders, then arms down"}
  ]
}'::jsonb
where id = 'shoulder_press';
