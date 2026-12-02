<?php

namespace App\Command;

use App\Entity\Device;
use App\Entity\Sensor;
use App\Repository\DeviceRepository;
use App\Repository\UserRepository;
use App\Service\DeviceTokenHasher;
use Doctrine\ORM\EntityManagerInterface;
use Symfony\Component\Console\Attribute\AsCommand;
use Symfony\Component\Console\Command\Command;
use Symfony\Component\Console\Input\InputInterface;
use Symfony\Component\Console\Input\InputOption;
use Symfony\Component\Console\Output\OutputInterface;
use Symfony\Component\Console\Style\SymfonyStyle;

#[AsCommand(
    name: 'app:setup-esp-device',
    description: 'Cree (ou reinitialise le token) du boitier ESP32 avec ses 4 capteurs (temperature, air_humidity, light, soil_moisture)',
)]
final class SetupEspDeviceCommand extends Command
{
    public function __construct(
        private readonly EntityManagerInterface $entityManager,
        private readonly UserRepository $userRepository,
        private readonly DeviceRepository $deviceRepository,
        private readonly DeviceTokenHasher $tokenHasher,
    ) {
        parent::__construct();
    }

    protected function configure(): void
    {
        $this
            ->addOption('user-id', null, InputOption::VALUE_REQUIRED, 'ID de l\'utilisateur proprietaire', '2')
            ->addOption('name', null, InputOption::VALUE_REQUIRED, 'Nom du boitier ESP32', 'ESP32-Serre-1')
            ->addOption('location', null, InputOption::VALUE_REQUIRED, 'Emplacement', 'Serre principale')
            ->addOption('reset-token', null, InputOption::VALUE_NONE, 'Regenere le token si le boitier existe deja');
    }

    protected function execute(InputInterface $input, OutputInterface $output): int
    {
        $io = new SymfonyStyle($input, $output);
        $userId = (int) $input->getOption('user-id');
        $name = (string) $input->getOption('name');
        $location = (string) $input->getOption('location');
        $resetToken = (bool) $input->getOption('reset-token');

        $user = $this->userRepository->find($userId) ?? $this->userRepository->findOneBy([], ['id' => 'ASC']);
        if ($user === null) {
            $io->error('Aucun utilisateur trouve en base de donnees.');
            return Command::FAILURE;
        }

        $device = $this->deviceRepository->findOneBy(['name' => $name, 'user' => $user]);
        if ($device !== null && !$resetToken) {
            $io->warning(sprintf(
                'Le boitier "%s" (id=%d) existe deja. Utilise --reset-token pour generer un nouveau token.',
                $device->getName(),
                $device->getId()
            ));
            return Command::SUCCESS;
        }

        $plainToken = $this->tokenHasher->generateToken();
        $tokenHash = $this->tokenHasher->hash($plainToken);

        if ($device === null) {
            $device = (new Device())
                ->setUser($user)
                ->setName($name)
                ->setLocation($location)
                ->setIsActive(true);

            $sensors = [
                ['type' => 'temperature', 'unit' => '°C', 'label' => 'DHT11 Temperature'],
                ['type' => 'air_humidity', 'unit' => '%', 'label' => 'DHT11 Humidite air'],
                ['type' => 'light', 'unit' => 'lux', 'label' => 'TSL2561 Luminosite'],
                ['type' => 'soil_moisture', 'unit' => '%', 'label' => 'Capteur Humidite sol'],
            ];

            foreach ($sensors as $spec) {
                $sensor = (new Sensor())
                    ->setType($spec['type'])
                    ->setUnit($spec['unit'])
                    ->setLabel($spec['label']);
                $device->addSensor($sensor);
            }

            $this->entityManager->persist($device);
        }

        $device->setApiTokenHash($tokenHash);
        $this->entityManager->flush();

        $io->success(sprintf('Boitier pret pour %s :', $user->getEmail()));
        $io->definitionList(
            ['ID_APPAREIL' => (string) $device->getId()],
            ['DEVICE_TOKEN' => $plainToken],
            ['Capteurs' => 'temperature (°C), air_humidity (%), light (lux), soil_moisture (%)']
        );

        return Command::SUCCESS;
    }
}
