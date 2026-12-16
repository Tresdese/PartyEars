from django.db import migrations, models


class Migration(migrations.Migration):

    dependencies = [
        ('parties', '0002_modelos_party'),
    ]

    operations = [
        # Copy of the name instead of asking auth on every read: party shows members and chat
        # authors without depending on auth (contract 2.5). Names never change, so it cannot
        # go stale; rows from before this migration stay null until the member joins again.
        migrations.RunSQL(
            sql='ALTER TABLE party.miembro_party ADD COLUMN nombre_usuario varchar(40)',
            reverse_sql='ALTER TABLE party.miembro_party DROP COLUMN nombre_usuario',
            state_operations=[
                migrations.AddField(
                    model_name='miembroparty',
                    name='nombre_usuario',
                    field=models.CharField(max_length=40, null=True),
                ),
            ],
        ),
    ]
