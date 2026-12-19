import argparse
import colorsys
import math

from PIL import Image

# Коэффициенты палитры относительно смягченного базового цвета
PALETTE_MAP = {
    "surface": (0.70, 0.09, ""),
    "surfaceSubtle": (0.80, 0.12, ""),
    "surfaceHover": (1.05, 0.15, ""),
    "surfaceInactiveHover": (0.85, 0.13, ""),
    "surfaceActive": (1.05, 0.22, ""),
    "surfaceActiveHover": (1.05, 0.27, ""),
    "surfaceActiveIcon": (1.00, 0.30, ""),
    # Элементы с прозрачностью (#AARRGGBB)
    "surfaceMenu": (0.75, 0.05, "f2"),
    "panelCollapsed": (0.55, 0.04, "d9"),
    "panelExpanded": (0.75, 0.05, "e6"),
    "border": (0.75, 0.13, ""),
    "borderSubtle": (0.75, 0.14, ""),
    "borderDivider": (0.75, 0.16, ""),
    "borderHover": (1.05, 0.26, ""),
    "borderActive": (1.00, 0.31, ""),
    "borderStrong": (1.05, 0.35, ""),
    "borderMuted": (0.75, 0.17, ""),
    "borderPreview": (1.10, 0.26, ""),
    "textPrimary": (0.00, 1.00, ""),  # Чистый белый
    "textSecondary": (1.75, 0.85, ""),
    "textMuted": (0.50, 0.60, ""),
    "textTertiary": (0.35, 0.48, ""),
    "textActive": (1.60, 0.83, ""),
    "textDisabled": (0.40, 0.39, ""),
}


def extract_dominant_color(image_path):
    """Этап 1: Находит основной атмосферный цвет изображения,

    отсекая темные коричневые тени и мелкие кислотные блики.
    """
    try:
        img = Image.open(image_path).convert("RGB")
        img = img.resize((150, 150), Image.Resampling.LANCZOS)

        raw = img.tobytes()
        pixels = zip(raw[0::3], raw[1::3], raw[2::3])

        num_bins = 36  # 36 секторов по 10 градусов
        weights = [0.0] * num_bins
        h_sums = [0.0] * num_bins
        s_sums = [0.0] * num_bins
        l_sums = [0.0] * num_bins

        total_valid = 0

        for r, g, b in pixels:
            # Реальная разница каналов (Chroma) защищает от ложной насыщенности в черных тенях
            chroma = (max(r, g, b) - min(r, g, b)) / 255.0
            h, l, s = colorsys.rgb_to_hls(r / 255.0, g / 255.0, b / 255.0)

            # Игнорируем околочерные тени (l < 0.08), засвеченный белый и серый шум
            if 0.08 <= l <= 0.92 and chroma >= 0.03:
                total_valid += 1
                hue_deg = h * 360.0
                weight = 1.0

                # 1. Подавляем темно-коричневые/кирпичные тени (которые глаз видит просто как темноту)
                if (hue_deg <= 48.0 or hue_deg >= 345.0) and l < 0.28 and s < 0.55:
                    weight *= 0.12

                # 2. Снижаем влияние мелких неоновых вывесок (слишком кислотных бликов)
                if s > 0.65:
                    weight *= 0.25

                # 3. Приоритет атмосферным полутонам (туман, небо, основной фон сцены)
                if 0.10 <= l <= 0.60 and 0.06 <= s <= 0.50:
                    weight *= 1.5

                bin_idx = int(round(h * num_bins)) % num_bins
                weights[bin_idx] += weight
                h_sums[bin_idx] += h * weight
                s_sums[bin_idx] += s * weight
                l_sums[bin_idx] += l * weight

        # Если картинка черно-белая
        if total_valid < (150 * 150 * 0.02) or max(weights) == 0:
            return 0.0, 0.5, 0.0, False

        # Сглаживаем соседние корзины (окно в 30°), чтобы объединить градиенты тумана/фона
        smoothed = [
            weights[(i - 1) % num_bins] + weights[i] + weights[(i + 1) % num_bins]
            for i in range(num_bins)
        ]
        best_bin = smoothed.index(max(smoothed))

        # Усредняем параметры внутри победившего кластера (3 соседних сектора)
        cluster_bins = [
            (best_bin - 1) % num_bins,
            best_bin,
            (best_bin + 1) % num_bins,
        ]
        total_w = sum(weights[idx] for idx in cluster_bins)

        dom_h = sum(h_sums[idx] for idx in cluster_bins) / total_w
        dom_s = sum(s_sums[idx] for idx in cluster_bins) / total_w
        dom_l = sum(l_sums[idx] for idx in cluster_bins) / total_w

        return dom_h, dom_l, dom_s, True
    except:
        return 1, 1, 1, True


def soften_color(h, l, s, is_colored):
    """Этап 2: Смягчает цвет до уровня Material You и корректирует

    оливково-желтые тона темных сцен в чистый темно-зеленый.
    """
    if not is_colored or s == 0.0:
        return h, 0.0

    hue_deg = (h * 360.0) % 360.0

    # В играх и на фото зеленый цвет из-за теплого света лежит в районе 50°..115° (оливковый).
    # Если сцена темная/средняя, дотягиваем его к чистому зеленому (~115°),
    # чтобы тема была благородной темно-зеленой, а не болотно-желтой.
    if 50.0 <= hue_deg <= 115.0 and l < 0.50:
        hue_deg = 115.0 - (115.0 - hue_deg) * 0.15
        h = hue_deg / 360.0

    # Мягкая компрессия насыщенности (диапазон 0.14 .. 0.22)
    soft_base_s = 0.12 + (math.sqrt(s) * 0.10)
    return h, soft_base_s


def hls_to_hex(h, l, s, alpha=""):
    """Конвертирует HLS в HEX строку."""
    s = max(0.0, min(1.0, s))
    l = max(0.0, min(1.0, l))
    r, g, b = colorsys.hls_to_rgb(h, l, s)
    r, g, b = int(round(r * 255)), int(round(g * 255)), int(round(b * 255))
    return f"#{alpha}{r:02x}{g:02x}{b:02x}"


def generate_palette(image_path, output_path):
    # 1. Извлекаем доминирующий цвет атмосферы/фона
    raw_h, raw_l, raw_s, is_colored = extract_dominant_color(image_path)
    raw_hex = hls_to_hex(raw_h, raw_l, raw_s)

    # 2. Смягчаем и гармонизируем оттенок
    hue, base_soft_sat = soften_color(raw_h, raw_l, raw_s, is_colored)

    # 3. Генерируем палитру
    lines = []
    for var_name, (sat_mult, target_light, alpha) in PALETTE_MAP.items():
        actual_sat = base_soft_sat * sat_mult if is_colored else 0.0
        hex_color = hls_to_hex(hue, target_light, actual_sat, alpha)
        lines.append(f'var {var_name} = "{hex_color}"')

    with open(output_path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")

    print(
        f"Исходный цвет сцены: {raw_hex} (Тон: {int(raw_h * 360)}°, Насыщенность: {int(raw_s * 100)}%)"
    )
    print(f"Тон палитры после смягчения: {int(hue * 360)}° -> {output_path}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(
        description="Генератор мягкой палитры из изображения."
    )
    parser.add_argument("image", help="Путь к входному изображению")
    parser.add_argument("output", help="Путь к выходному файлу с палитрой")

    args = parser.parse_args()
    generate_palette(args.image, args.output)
