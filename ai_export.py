import os

files_to_export = [
    "README.md",
    "staj_raporu_notlari.txt",
    "server/server.py",
    "server/requirements.txt",
    "remote_control_client/lib/main.dart",
    "remote_control_client/lib/screens/connect_screen.dart",
    "remote_control_client/lib/screens/remote_screen.dart",
]

output_file = "AI_ICIN_PROJE_KODLARI.txt"

with open(output_file, "w", encoding="utf-8") as out_f:
    out_f.write("Aşağıda 'Uzaktan Komuta Sistemi' projeme ait tüm kaynak kodlar ve dokümantasyonlar yer almaktadır:\n\n")
    
    for file_path in files_to_export:
        if os.path.exists(file_path):
            out_f.write(f"\n{'='*60}\n")
            out_f.write(f"DOSYA: {file_path}\n")
            out_f.write(f"{'='*60}\n\n")
            with open(file_path, "r", encoding="utf-8") as in_f:
                out_f.write(in_f.read())
            out_f.write("\n")
        else:
            print(f"Bulunamadi: {file_path}")

print(f"Tum kodlar {output_file} dosyasinda birlestirildi!")
