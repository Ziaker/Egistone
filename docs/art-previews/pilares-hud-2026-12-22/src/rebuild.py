"""Rebuild from the first-edition backup without using the interactive viewport."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).parent))
import refit as r

r.CANDIDATE=r.OUT/'novo.blend'
print('Sculpting',flush=True)
r.sculpt()
print('Baking',flush=True)
r.bake()

