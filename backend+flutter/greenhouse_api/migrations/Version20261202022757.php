<?php

declare(strict_types=1);

namespace DoctrineMigrations;

use Doctrine\DBAL\Schema\Schema;
use Doctrine\Migrations\AbstractMigration;

/**
 * Auto-generated Migration: Please modify to your needs!
 */
final class Version20261202022757 extends AbstractMigration
{
    public function getDescription(): string
    {
        return 'Intensité / ouverture (0-100 %) des commandes';
    }

    public function up(Schema $schema): void
    {
        // this up() migration is auto-generated, please modify it to your needs
        $this->addSql('ALTER TABLE commands ADD value INT DEFAULT NULL');
        $this->addSql('ALTER TABLE commands ADD CONSTRAINT commands_value_check CHECK (value IS NULL OR (value >= 0 AND value <= 100))');
    }

    public function down(Schema $schema): void
    {
        // this down() migration is auto-generated, please modify it to your needs
        $this->addSql('ALTER TABLE commands DROP value');
    }
}
