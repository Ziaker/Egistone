"""HUD B portrait of Sobek as a boss, from the painting the creator approved (2027-01-01: "aprovo, sim").
Same framing as Ra, Anubis and Set. Run: python tools/art/sobek_portrait.py"""
import os
import horus_icons_fit as fit

SRC = os.path.join(fit.ROOT, "docs", "art-previews", "sobek-gestos-2026-12-25", "referencias", "1-sobek-retrato-aprovado.png")
im = fit.clean_jpg(SRC)
page, m = fit.place_in_canvas(im, (368, 454), target_sq_w=298, target_sq_bot=412, min_top=24, min_side=24)
fit.save_hud_portrait(page, "portrait_sobek", 731)
print(m)
