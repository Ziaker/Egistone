"""Layers of Set's living title, cut from the painting the creator sent (2026-12-29).
  python tools/art/title_alive/set_layers.py SOURCE.png OUT_DIR PREVIEW.png
Everything is in the art px of bg_title_set (941x1672): the source moved DOWN px lower, its plain sky filling the top."""
import sys, cv2, numpy as np
src, out, prev = sys.argv[1:4]
DOWN = 96
raw = cv2.imread(src); H, W = raw.shape[:2]
band = raw[:DOWN // 2]
art = np.concatenate([band, band[::-1], raw], 0)[:H]
hsv = cv2.cvtColor(art, cv2.COLOR_BGR2HSV); lab = cv2.cvtColor(art, cv2.COLOR_BGR2LAB).astype(np.float32)
sh = lambda P: np.array([(x, y + DOWN) for x, y in P], np.int32)
# rough outline of Set and the rock, source px; grabCut finds the ink line inside a band around it
FIG = sh([(195,335),(240,300),(255,265),(320,255),(362,250),(362,225),(400,203),(445,208),(467,245),(455,290),(410,307),(385,298),(355,325),(300,350),
 (278,400),(275,468),(330,515),(385,555),(395,520),(368,495),(430,455),(424,335),(490,323),(480,430),(512,440),(545,340),(596,357),(558,458),(600,480),(625,505),(612,532),(562,510),(556,560),
 (552,600),(625,610),(715,660),(745,690),(820,730),(833,775),(815,815),(870,930),(868,1010),(800,1130),(700,1182),(690,1200),(762,1300),(735,1375),(685,1395),(692,1430),(705,1490),(845,1575),(848,1600),
 (941,1622),(941,1672),(0,1672),(0,1345),(90,1335),(95,1270),(175,1215),(172,1140),(65,1075),(105,960),(235,885),(245,800),(275,730),(262,660),(180,600),(130,500),(150,440),(230,350)])
poly = np.zeros((H, W), np.uint8); cv2.fillPoly(poly, [FIG], 255)
k = lambda r: cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))
gc = np.full((H, W), cv2.GC_BGD, np.uint8)
gc[cv2.dilate(poly, k(14)) > 0] = cv2.GC_PR_BGD; gc[poly > 0] = cv2.GC_PR_FGD; gc[cv2.erode(poly, k(16)) > 0] = cv2.GC_FGD
cv2.grabCut(art, gc, None, np.zeros((1, 65)), np.zeros((1, 65)), 6, cv2.GC_INIT_WITH_MASK)
fig = np.where((gc == 1) | (gc == 3), 255, 0).astype(np.uint8)
# the back of the skirt behind the knee and the whiskers, by colour inside small boxes
b = art.astype(int); near = np.zeros((H, W), bool); near[1150:1300, 85:200] = True
fig[near & (b[..., 2] < 120)] = 255
near[:] = False; near[540:620, 355:470] = True
bg = cv2.medianBlur(art, 41).astype(int)
fig[near & (np.abs(b - bg).sum(2) > 45)] = 255
fig = cv2.morphologyEx(fig, cv2.MORPH_CLOSE, k(4))
n, lb, st, _ = cv2.connectedComponentsWithStats(fig); fig = np.where(lb == 1 + np.argmax(st[1:, 4]), 255, 0).astype(np.uint8)
inv = 255 - fig; n, lb, st, _ = cv2.connectedComponentsWithStats(inv)
for i in range(1, n):
    if st[i, 4] < 400: fig[lb == i] = 255
# the sky seen between the whiskers is sky
tone = cv2.GaussianBlur(art, (0, 0), 1.2).astype(int)
gap = np.zeros((H, W), bool); gap[535:640, 360:434] = True
gap &= (np.abs(tone - np.array(art[560:600, 330:352].reshape(-1, 3).mean(0), int)).sum(2) < 40)
gap = cv2.morphologyEx(gap.astype(np.uint8), cv2.MORPH_OPEN, k(2)); fig[gap > 0] = 0
# far ruins and pyramid stay still
still = np.zeros((H, W), np.uint8); cv2.fillPoly(still, [sh([(690,1240),(765,1165),(830,1160),(905,1080),(941,1130),(941,1450),(700,1450)])], 255)
sky = np.clip(cv2.GaussianBlur(cv2.erode(255 - fig, k(3)), (0, 0), 2.0), 0, 255).astype(np.float32) / 255
sky *= 1 - cv2.GaussianBlur(still, (0, 0), 14).astype(np.float32) / 255
yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
sky *= np.clip((1500 - yy) / 160, 0, 1)
# sky without Set: only a rim of ~60 px is ever seen
hole = cv2.dilate(fig, k(5))
small = cv2.resize(art, (W // 2, H // 2), interpolation=cv2.INTER_AREA); sh2 = cv2.resize(hole, (W // 2, H // 2), interpolation=cv2.INTER_NEAREST)
fill = cv2.resize(cv2.inpaint(small, sh2, 9, cv2.INPAINT_TELEA), (W, H), interpolation=cv2.INTER_CUBIC)
g = np.random.default_rng(3).normal(0, 3.0, (H, W, 1)); fill = np.clip(fill + cv2.GaussianBlur(g.astype(np.float32), (0, 0), .8)[..., None] * 1.6, 0, 255)
a = cv2.GaussianBlur(hole, (0, 0), 1.5)[..., None] / 255.
plate = (art * (1 - a) + fill * a).astype(np.uint8)
# the fine edge for the storm: what looks like the sky behind it AND touches the open sky is sky; the ink line stops it, so
# the cream of the mallet and the teeth stay his. On the line itself the share of sky in each pixel is kept.
diff = np.abs(cv2.GaussianBlur(art, (0, 0), .5).astype(np.float32) - cv2.GaussianBlur(plate, (0, 0), 3.0).astype(np.float32)).sum(2)
open_sky = cv2.dilate(fig, k(9)) == 0
like = ((diff < 62) & (cv2.erode(fig, k(13)) == 0)) | open_sky
n, lb, st, _ = cv2.connectedComponentsWithStats(like.astype(np.uint8), connectivity=4)
reach = np.isin(lb, np.unique(lb[open_sky & like])) & like
for i in range(1, n):                                          # sky shut in between whiskers, hair and ink
    x, y, w, h, area = st[i]
    if area >= 2 and 345 < x < 425 and 530 < y < 665 and diff[lb == i].mean() < 56: reach |= lb == i
solid = cv2.dilate(diff, k(2))                                  # how far from the sky the ink next to it is
share = np.clip((diff - 26) / np.maximum(solid * .82 - 26, 30), 0, 1)
rim = (cv2.dilate(reach.astype(np.uint8), k(2)) > 0)
matte = np.where(reach & ~rim, 0, np.where(rim, share, 1.0)); matte[open_sky] = 0
matte[reach & (cv2.erode(reach.astype(np.uint8), k(1)) > 0)] = 0
matte[1290:] = np.maximum(matte[1290:], fig[1290:] / 255.)      # the rock and the ruins keep the plain cut
matte = (matte * 255).astype(np.uint8)
# the forearm and the hand, one piece: orange on the cream drum and on the sky (art px)
x0, y0, x1, y1 = 600, 820, 860, 1040
box = np.zeros((H, W), np.uint8)
cv2.fillPoly(box, [np.array([(708,824),(852,824),(850,905),(806,922),(791,925),(792,1005),(780,1022),(700,1022),(640,985),(640,885),(680,885),(714,876),(730,876),(720,860),(708,848)], np.int32)], 255)
sure = (hsv[..., 1] > 135) & (hsv[..., 0] < 16) & (hsv[..., 2] > 150) & (box > 0) & (fig > 0)
hg = np.full((H, W), cv2.GC_BGD, np.uint8); hg[(box > 0) & (fig > 0)] = cv2.GC_PR_BGD
hg[(cv2.dilate(sure.astype(np.uint8), k(3)) > 0) & (fig > 0)] = cv2.GC_PR_FGD; hg[sure] = cv2.GC_FGD
hg[(hsv[..., 1] < 95) & (hsv[..., 2] > 190)] = cv2.GC_BGD
c0 = (slice(y0, y1), slice(x0, x1)); sub = hg[c0].copy()
cv2.grabCut(art[c0].copy(), sub, None, np.zeros((1, 65)), np.zeros((1, 65)), 4, cv2.GC_INIT_WITH_MASK)
hand = np.zeros((H, W), np.uint8); hand[c0] = np.where((sub == 1) | (sub == 3), 255, 0)
up = np.zeros((H, W), bool); up[824:905, 712:852] = True                       # the forearm is all his, shadows and hair too
hand[up & (fig > 0) & (box > 0) & (hsv[..., 0] < 16) & (hsv[..., 1] > 100)] = 255
hand = cv2.morphologyEx(cv2.morphologyEx(hand, cv2.MORPH_CLOSE, k(2)), cv2.MORPH_OPEN, k(1))
n, lb, st, _ = cv2.connectedComponentsWithStats(hand); hand = np.where(lb == 1 + np.argmax(st[1:, 4]), 255, 0).astype(np.uint8)
# what is under it: the skin copied from the empty part of the drum, the rim filled in, the sky beside it
hh = cv2.dilate(hand, k(12)); hh[925:, 797:] = 0
big = (slice(y0 - 60, y1 + 20), slice(x0 - 60, x1 + 60))
drum = art.copy(); drum[big] = cv2.inpaint(art[big], hh[big], 7, cv2.INPAINT_TELEA)
face = np.zeros((H, W), np.uint8); cv2.ellipse(face, ((633.5, 1018), (264, 388), 47.57), 255, -1)
clone = np.roll(art, (-120, 145), (0, 1)).astype(np.float32); low = cv2.GaussianBlur(clone, (0, 0), 24)
tone = cv2.GaussianBlur(np.roll(art, (-40, 90), (0, 1)).astype(np.float32), (0, 0), 24)
fm = cv2.GaussianBlur(cv2.min(cv2.erode(face, k(5)), hh), (0, 0), 3.0)[..., None] / 255.
drum = drum * (1 - fm) + np.clip(clone - low + (tone * .5 + np.float32((150, 205, 238)) * .5), 0, 255) * fm
out_sky = cv2.GaussianBlur(cv2.max(cv2.bitwise_and(hand, cv2.inRange(xx + (yy - 890) * .45, 806, 2000) * (yy < 918).astype(np.uint8)), 255 - fig), (0, 0), 1.2)[..., None] / 255.
drum = (drum * (1 - out_sky) + plate * out_sky)[y0:y1, x0:x1].astype(np.uint8)
ha = cv2.GaussianBlur(hand, (0, 0), .8)[y0:y1, x0:x1]
# the rim of the cut carries cream from the drum: it would shine over his belly when the hand goes up, so it takes the ink colour
rim = (cv2.erode(hand, k(2)) == 0) & (hsv[..., 1] < 125) & (hsv[..., 2] > 95)
fold = (slice(844, 888), slice(690, 742))                                        # the fold of the wrist keeps bits of the drum deeper in
rim[fold] |= ((cv2.erode(hand, k(7)) == 0) & (hsv[..., 1] < 140) & (hsv[..., 2] > 85))[fold]
hrgb = np.where(rim[..., None], np.uint8((38, 34, 66)), art)[y0:y1, x0:x1].astype(np.uint8)
ez = [cv2.IMWRITE_WEBP_QUALITY, 95]
cv2.imwrite(out + '/bg_title_set.webp', art, ez)
cv2.imwrite(out + '/alive/set_mask.png', np.dstack([matte, np.zeros_like(fig), (sky * 255).astype(np.uint8)]))   # BGR: B figure, R moving sky
cv2.imwrite(out + '/alive/set_sky.webp', plate, [cv2.IMWRITE_WEBP_QUALITY, 92])
cv2.imwrite(out + '/alive/set_hand.png', np.dstack([hrgb, ha])); 
under = cv2.GaussianBlur(cv2.max(cv2.min(cv2.dilate(hand, k(11)), face), hand), (0, 0), 2.0)[y0:y1, x0:x1]      # alpha: hand and its painted shadow
cv2.imwrite(out + '/alive/set_skin.png', np.dstack([drum, under]))
o = art.copy(); o[..., 0] = np.where(fig > 0, 255, o[..., 0])
cs, _ = cv2.findContours(hand, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE); cv2.drawContours(o, cs, -1, (0, 255, 0), 2)
c = np.zeros((y1 - y0, x1 - x0, 3), np.uint8) + 90; m = ha[..., None] / 255.; c = (c * (1 - m) + hrgb * m).astype(np.uint8)
side = np.zeros((H, 520, 3), np.uint8); side[:440] = cv2.resize(c, (520, 440)); side[450:890] = cv2.resize(drum, (520, 440)); side[896:, :436] = cv2.resize((sky * 255).astype(np.uint8), (436, 776))[:, :, None]
cv2.imwrite(prev, np.concatenate([o, plate, side], 1))
