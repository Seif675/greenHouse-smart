<?php

namespace App\Tests\Service;

use App\Exception\ApiException;
use App\Service\PlantDiseaseClassifier;
use PHPUnit\Framework\TestCase;

final class PlantDiseaseClassifierTest extends TestCase
{
    private PlantDiseaseClassifier $classifier;

    protected function setUp(): void
    {
        if (!extension_loaded('ffi') || !extension_loaded('gd')) {
            self::markTestSkipped('Extensions ffi et gd nécessaires (php -d extension=ffi -d extension=gd -d ffi.enable=1).');
        }
        $this->classifier = new PlantDiseaseClassifier(dirname(__DIR__, 2).'/ml/plant_disease');
    }

    public function testDetectsLateBlightOnTomatoLeaf(): void
    {
        $result = $this->classifier->classify((string) file_get_contents(__DIR__.'/../fixtures/leaves/tomate_mildiou.jpg'));

        self::assertSame('Tomate', $result['plant']);
        self::assertSame('Mildiou', $result['disease']);
        self::assertFalse($result['healthy']);
        self::assertGreaterThan(0.9, $result['confidence']);
        self::assertCount(3, $result['top']);
        self::assertNotSame('', $result['advice']);
    }

    public function testRecognisesHealthyTomatoLeaf(): void
    {
        $result = $this->classifier->classify((string) file_get_contents(__DIR__.'/../fixtures/leaves/tomate_saine.jpg'));

        self::assertSame('Tomate', $result['plant']);
        self::assertTrue($result['healthy']);
        self::assertNull($result['disease']);
    }

    public function testRejectsSomethingThatIsNotAnImage(): void
    {
        $this->expectException(ApiException::class);
        $this->classifier->classify('pas une image');
    }
}
