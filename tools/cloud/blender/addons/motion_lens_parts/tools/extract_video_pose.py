"""Script CLI auxiliar (fora do Blender) para extrair poses 3D de vídeos .mp4 usando MediaPipe Pose.

Uso:
    python extract_video_pose.py referencia.mp4 -o referencia_pose.json
Depois, aponte 'Pose Externa (Video JSON/CSV)' no painel Comparacao do Motion Lens para `referencia_pose.json`.
Na primeira vez ele baixa o modelo de pose do Google (30 MB); sem internet, passe o arquivo em --model.
"""
from __future__ import annotations

import argparse
import json
import os
import sys
import urllib.request


MODEL_URL = "https://storage.googleapis.com/mediapipe-models/pose_landmarker/pose_landmarker_heavy/float16/latest/pose_landmarker_heavy.task"


def load_model(path: str = "") -> bytes:
    path = path or os.path.join(os.path.expanduser("~"), ".cache", "motion_lens", os.path.basename(MODEL_URL))
    if not os.path.isfile(path):
        print(f"Baixando o modelo de pose para {path}")
        os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
        try:
            urllib.request.urlretrieve(MODEL_URL, path + ".parcial")
        except OSError as exc:
            raise SystemExit(f"Nao foi possivel baixar o modelo ({exc}). Baixe {MODEL_URL} e passe o arquivo em --model") from exc
        os.replace(path + ".parcial", path)
    with open(path, "rb") as handle:
        return handle.read()


def extract_pose_from_video(video_path: str, output_path: str, model_path: str = "") -> dict:
    try:
        import cv2
        import mediapipe as mp
        from mediapipe.tasks.python import BaseOptions, vision
    except ImportError as exc:
        raise SystemExit(
            "Instale opencv-python e mediapipe em um ambiente Python externo para extrair poses de video:\n"
            "  pip install opencv-python mediapipe"
        ) from exc

    cap = cv2.VideoCapture(video_path)
    if not cap.isOpened():
        raise SystemExit(f"Nao foi possivel abrir o video: {video_path}")

    fps = float(cap.get(cv2.CAP_PROP_FPS) or 30.0)
    landmarks_per_frame = []
    options = vision.PoseLandmarkerOptions(
        base_options=BaseOptions(model_asset_buffer=load_model(model_path)), running_mode=vision.RunningMode.VIDEO)

    with vision.PoseLandmarker.create_from_options(options) as pose:
        while True:
            ok, frame = cap.read()
            if not ok:
                break
            image = mp.Image(image_format=mp.ImageFormat.SRGB, data=cv2.cvtColor(frame, cv2.COLOR_BGR2RGB))
            found = pose.detect_for_video(image, int(len(landmarks_per_frame) * 1000.0 / fps)).pose_world_landmarks
            # Quadro em que ninguém foi achado entra vazio: pulá-lo adiantaria o resto, e repetir o anterior inventaria uma pausa
            landmarks_per_frame.append({
                "landmarks": [
                    {"x": round(float(lm.x), 5), "y": round(float(lm.y), 5), "z": round(float(lm.z), 5)}
                    for lm in (found[0] if found else ())
                ]
            })
    cap.release()
    if not any(item["landmarks"] for item in landmarks_per_frame):
        raise SystemExit(f"Nenhuma pessoa encontrada em {video_path}")

    payload = {
        "schema": "motion-lens.pose-track/1",
        "source_video": video_path,
        "fps": round(fps, 3),
        "landmarks_per_frame": landmarks_per_frame,
    }
    with open(output_path, "w", encoding="utf-8") as handle:
        json.dump(payload, handle, ensure_ascii=False, indent=2)
    return payload


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Extrai trilha de pose 3D MediaPipe para o Motion Lens")
    parser.add_argument("video", help="Arquivo de video (.mp4, .mov, .webm)")
    parser.add_argument("-o", "--output", default="reference_pose_track.json", help="JSON de saida")
    parser.add_argument("--model", default="", help="Modelo pose_landmarker .task; sem ele, baixa o do Google na primeira vez")
    args = parser.parse_args(argv)
    payload = extract_pose_from_video(args.video, args.output, args.model)
    seen = sum(1 for item in payload["landmarks_per_frame"] if item["landmarks"])
    print(f"Extraidos {seen} de {len(payload['landmarks_per_frame'])} frames ({payload['fps']} FPS) -> {args.output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
