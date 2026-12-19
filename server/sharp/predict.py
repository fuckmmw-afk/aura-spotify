"""SHARP on the CPU (gsplat is not needed to predict). usage: predict.py cover.jpg scene.ply"""
import sys, time, json
from pathlib import Path
import torch, torch.nn.functional as F
from sharp.models import PredictorParams, create_predictor
from sharp.utils import io
from sharp.utils.gaussians import save_ply, unproject_gaussians

URL = "https://ml-site.cdn-apple.com/models/sharp/sharp_2572gikvuh.pt"
torch.set_num_threads(torch.get_num_threads())
t = time.time()
model = create_predictor(PredictorParams())
model.load_state_dict(torch.hub.load_state_dict_from_url(URL, progress=False, map_location="cpu"))
model.eval()
load_s = time.time() - t
img, _, f_px = io.load_rgb(Path(sys.argv[1]))
h, w = img.shape[:2]
t = time.time()
with torch.no_grad():
    x = torch.from_numpy(img.copy()).float().permute(2, 0, 1)[None] / 255.0
    x = F.interpolate(x, size=(1536, 1536), mode="bilinear", align_corners=True)
    g_ndc = model(x, torch.tensor([f_px / w]).float())
    K = torch.tensor([[f_px, 0, w / 2, 0], [0, f_px, h / 2, 0], [0, 0, 1, 0], [0, 0, 0, 1]]).float()
    K[0] *= 1536 / w; K[1] *= 1536 / h
    g = unproject_gaussians(g_ndc, torch.eye(4), K, (1536, 1536))
pred_s = time.time() - t
save_ply(g, f_px, (h, w), Path(sys.argv[2]))
print(json.dumps({"load_s": round(load_s, 1), "predict_cpu_s": round(pred_s, 1), "gaussians": int(g.mean_vectors.shape[-2]), "f_px": round(float(f_px), 1)}))
