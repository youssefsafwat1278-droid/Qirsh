# Qirsh 1.1 issues

| ID | Finding | State |
|---|---|---|
| V11-01 | The previous transaction write path stripped the optional source when saving income. | Fixed in the local branch. Income names are stored as labels without creating merchant records. |
| V11-02 | An optional update announcement needs a version ceiling to stop showing after upgrade. The 1.0 delivery path uses catalog sync. | Admin validation and client filtering implemented. A live 1.0-to-1.1 check is pending. Clients with cloud catalog sync disabled do not receive a fresh announcement through the existing 1.0 delivery path. |
| V11-03 | The shared Qirsh SR link needs verification in Apple Shortcuts. | The public iCloud page resolves as Qirsh SR, and the app launches that URL. Import and execution on a physical iPhone are pending. |
| V11-04 | Devices can choose different financial month boundaries. | The day is saved in the local account database and applies on that device. The preference is outside Cloud Sync and backup transfer in 1.1. |
