<?php

namespace App\Service;

use App\Exception\ApiException;
use OnnxRuntime\InferenceSession;
use Symfony\Component\DependencyInjection\Attribute\Autowire;
use Symfony\Component\HttpFoundation\Response;

/**
 * Diagnostic des maladies des feuilles par intelligence artificielle.
 *
 * Modèle : MobileNetV2 entraîné sur PlantVillage (38 classes : 14 plantes, saines ou malades),
 * exporté au format ONNX et exécuté directement dans PHP avec ONNX Runtime (extension FFI).
 * Pré-traitement identique à l'entraînement : redimensionnement (petit côté 256 px),
 * recadrage central 224 x 224, pixels ramenés dans [-1, 1].
 */
final class PlantDiseaseClassifier
{
    private ?InferenceSession $session = null;

    /** @var array<string, mixed>|null */
    private ?array $catalog = null;

    public function __construct(
        #[Autowire('%kernel.project_dir%/ml/plant_disease')]
        private readonly string $modelDir,
    ) {
    }

    /**
     * @return array{plant: string, disease: ?string, healthy: bool, label: string, confidence: float, advice: string,
     *               top: list<array{plant: string, disease: ?string, healthy: bool, confidence: float}>}
     */
    public function classify(string $imageBytes): array
    {
        $input = $this->preprocess($imageBytes);

        $outputs = $this->session()->run(null, ['pixel_values' => $input]);
        $logits = $outputs[0][0];

        // Softmax : scores -> probabilités
        $max = max($logits);
        $exp = array_map(static fn (float $z): float => exp($z - $max), $logits);
        $sum = array_sum($exp);
        $probabilities = array_map(static fn (float $e): float => $e / $sum, $exp);

        arsort($probabilities);
        $classes = $this->catalog()['classes'];

        $top = [];
        foreach (array_slice($probabilities, 0, 3, true) as $index => $probability) {
            $class = $classes[$index];
            $top[] = [
                'plant' => $class['plant'],
                'disease' => $class['disease'],
                'healthy' => $class['healthy'],
                'confidence' => round($probability, 4),
            ];
        }

        $bestIndex = array_key_first($probabilities);
        $best = $classes[$bestIndex];

        return [
            'plant' => $best['plant'],
            'disease' => $best['disease'],
            'healthy' => $best['healthy'],
            'label' => $best['label'],
            'confidence' => round($probabilities[$bestIndex], 4),
            'advice' => $best['advice'],
            'top' => $top,
        ];
    }

    public function modelName(): string
    {
        return (string) $this->catalog()['model'];
    }

    /**
     * Image JPEG/PNG -> tenseur [1][3][224][224] normalisé.
     *
     * @return list<list<list<list<float>>>>
     */
    private function preprocess(string $imageBytes): array
    {
        if (!function_exists('imagecreatefromstring')) {
            throw new ApiException(Response::HTTP_SERVICE_UNAVAILABLE, 'AI_UNAVAILABLE', 'Extension GD absente sur le serveur.');
        }

        $image = @imagecreatefromstring($imageBytes);
        if ($image === false) {
            throw new ApiException(Response::HTTP_UNPROCESSABLE_ENTITY, 'INVALID_IMAGE', 'Image illisible (JPEG ou PNG attendu).');
        }

        $catalog = $this->catalog();
        $size = (int) $catalog['inputSize'];
        $shortEdge = (int) $catalog['resizeShortestEdge'];

        $width = imagesx($image);
        $height = imagesy($image);
        $scale = $shortEdge / min($width, $height);
        $newWidth = max($size, (int) round($width * $scale));
        $newHeight = max($size, (int) round($height * $scale));

        $resized = imagecreatetruecolor($newWidth, $newHeight);
        imagecopyresampled($resized, $image, 0, 0, 0, 0, $newWidth, $newHeight, $width, $height);

        $left = intdiv($newWidth - $size, 2);
        $top = intdiv($newHeight - $size, 2);

        [$meanR, $meanG, $meanB] = $catalog['mean'];
        [$stdR, $stdG, $stdB] = $catalog['std'];

        $red = $green = $blue = [];
        for ($y = 0; $y < $size; ++$y) {
            $rowR = $rowG = $rowB = [];
            for ($x = 0; $x < $size; ++$x) {
                $rgb = imagecolorat($resized, $left + $x, $top + $y);
                $rowR[] = ((($rgb >> 16) & 0xFF) / 255 - $meanR) / $stdR;
                $rowG[] = ((($rgb >> 8) & 0xFF) / 255 - $meanG) / $stdG;
                $rowB[] = (($rgb & 0xFF) / 255 - $meanB) / $stdB;
            }
            $red[] = $rowR;
            $green[] = $rowG;
            $blue[] = $rowB;
        }

        return [[$red, $green, $blue]];
    }

    private function session(): InferenceSession
    {
        if ($this->session === null) {
            if (!extension_loaded('ffi')) {
                throw new ApiException(Response::HTTP_SERVICE_UNAVAILABLE, 'AI_UNAVAILABLE', 'Extension FFI absente : le modèle IA ne peut pas être chargé.');
            }
            $this->session = new InferenceSession($this->modelDir.'/model.onnx');
        }

        return $this->session;
    }

    /**
     * @return array<string, mixed>
     */
    private function catalog(): array
    {
        if ($this->catalog === null) {
            $this->catalog = json_decode((string) file_get_contents($this->modelDir.'/labels.json'), true, flags: \JSON_THROW_ON_ERROR);
        }

        return $this->catalog;
    }
}
