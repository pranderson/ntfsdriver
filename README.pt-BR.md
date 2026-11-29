<div align="center">

<img src="docs/images/icon.png" width="128" alt="Ícone do NTFS Driver">

# NTFS Driver

**Leia _e grave_ em discos do Windows (NTFS) no seu Mac — grátis e de código aberto.**

Um app bonito na barra de menus que deixa discos NTFS graváveis assim que você os conecta,
usando o motor consagrado [ntfs-3g](https://github.com/tuxera/ntfs-3g) e o [macFUSE](https://macfuse.github.io).

[![Licença: MIT](https://img.shields.io/badge/Licen%C3%A7a-MIT-6E56F8.svg)](LICENSE)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-2D9CF6.svg)
![Apple Silicon e Intel](https://img.shields.io/badge/Apple%20Silicon%20e%20Intel-suportado-34C759.svg)
![Sem extensão de kernel](https://img.shields.io/badge/extens%C3%A3o%20de%20kernel-n%C3%A3o%20precisa-FF9F0A.svg)

[**English**](README.md) · [Como funciona](docs/HOW-IT-WORKS.md) · [Solução de problemas](docs/TROUBLESHOOTING.md)

<br>

<img src="docs/images/screenshot-dark-ptbr.png" width="380" alt="Menu do NTFS Driver — escuro"> &nbsp;
<img src="docs/images/settings-dark-ptbr.png" width="380" alt="Ajustes do NTFS Driver — escuro">

</div>

---

> [!WARNING]
> **Use por sua conta e risco.** Este software é fornecido **"como está", sem garantia de qualquer tipo** (veja a [LICENSE](LICENSE)).
> Os autores não se responsabilizam por perda de dados ou danos. **Mantenha sempre um backup dos arquivos importantes** antes de gravar em qualquer disco.

## Por quê

O macOS só consegue **ler** discos NTFS. Drivers comerciais resolvem isso, mas custam dinheiro a cada nova versão do macOS.
O **NTFS Driver** oferece a mesma experiência do dia a dia, de graça:

- 🔌 **Conectou, gravou** — discos NTFS são remontados com escrita automaticamente (dá para desligar).
- 🎛️ **Controle na barra de menus** — veja todos os discos NTFS, o estado e o espaço livre de cada um.
- ⏏️ **Ejeção segura** — espera todos os dados pendentes chegarem ao disco antes de liberar a remoção.
- 🔒 **Somente leitura por disco** — marque os discos que você nunca quer modificar.
- 🩺 **Verificação** — checagem de consistência NTFS somente leitura (`ntfsfix --no-action`).
- 🏷️ **Amigo do Finder** — atributos estendidos, etiquetas e resource forks funcionam (`user_xattr`); nomes que o Windows não aceita são bloqueados.
- 🛡️ **Protege seus dados** — recusa gravar em discos que o Windows deixou hibernados (Inicialização Rápida), a principal causa de corrupção em NTFS.
- 🔧 **Repara journals órfãos** — disco de um PC com Windows que você não tem mais? Feche o journal que ele deixou aberto, com uma cópia de segurança exata antes.
- 🚫 **Sem extensão de kernel** — usa o backend FSKit do macFUSE no macOS 26+, sem reduzir a segurança do Mac.
- 🌍 **Português (Brasil) e inglês**, modo claro e escuro.

## Instalação

Você precisa do [Homebrew](https://brew.sh) e das Command Line Tools do Xcode (`xcode-select --install`). O Xcode completo **não** é necessário.

```bash
git clone https://github.com/pranderson/ntfsdriver.git
cd ntfsdriver
./scripts/install.sh
```

O instalador explica cada etapa e pede sua senha de administrador uma única vez. Ele:

1. instala o **macFUSE** pelo Homebrew (se faltar);
2. baixa o código-fonte oficial do **ntfs-3g**, **confere o SHA-256** e compila localmente;
3. instala o motor e um pequeno assistente privilegiado, ambos **pertencentes ao root**;
4. compila e instala o **NTFS Driver.app** em `/Applications`.

### Último passo no macOS 26 ou posterior — ativar o macFUSE

Abra **Ajustes do Sistema › Geral › Itens de Início e Extensões**, desça até **Extensões**, escolha
**Extensões do Sistema de Arquivos** (ⓘ) e ative o **macFUSE**. Sem isso, o macOS bloqueia a montagem.

## Uso

Clique no ícone de disco na barra de menus.

| Botão | O que faz |
| --- | --- |
| **Ativar escrita** | Remonta o disco com leitura e escrita. |
| **Abrir** | Abre o disco no Finder. |
| ⏏ **Ejetar** | Grava tudo que estiver pendente e ejeta. Aguarde o aviso de que é seguro desconectar. |
| ⋯ **Mais** | Montar somente leitura · Desmontar · Verificar volume · Sempre montar somente leitura |
| 🔧 **Reparar…** | Aparece quando o Windows deixou o journal do disco aberto e esse PC não existe mais — fecha o journal depois de salvar uma cópia de segurança. |

Ajustes (ícone de engrenagem): escrita automática, abrir ao iniciar sessão, status dos componentes, registro.

### Regras de ouro para discos NTFS

1. **Sempre ejete** antes de desconectar.
2. **Desligue o Windows por completo** (Shift + Desligar) ou desative a *Inicialização Rápida*. Caso contrário o disco fica em estado hibernado e o NTFS Driver o mantém somente leitura para protegê-lo.
3. **Tenha backup.** Nenhum driver protege contra um disco com defeito ou um cabo puxado no meio da gravação.

## Como funciona

```mermaid
flowchart LR
    A[App da barra de menus<br/>SwiftUI] -- "sudo -n (sem senha)" --> B[Assistente privilegiado<br/>do root, valida tudo]
    B -- montar / desmontar / verificar --> C[ntfs-3g<br/>compilado do fonte]
    C <--> D[macFUSE<br/>backend FSKit ou kext]
    D <--> E[(Disco NTFS<br/>externo)]
```

- O **app** nunca roda como root. Ele monitora os discos com o Disk Arbitration e chama o assistente via `sudo -n`.
- O **assistente** só aceita `mount | unmount | verify <diskNsM>`, recusa discos internos, discos inteiros e qualquer coisa que não seja NTFS, e é autorizado por uma única regra validada pelo `visudo` em `/etc/sudoers.d/ntfsdriver`.
- O **ntfs-3g roda como você**, nunca como root (exigência do FSKit, e mais seguro): o assistente só libera ao seu usuário a partição externa validada, enquanto ela estiver montada.

Detalhes e o modelo de segurança completo: [docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md).

## Desinstalação

```bash
./scripts/uninstall.sh            # app, motor, assistente e regra do sudo
brew uninstall --cask macfuse     # opcional
```

## Perguntas frequentes

<details>
<summary><b>É tão bom quanto o Paragon / Tuxera?</b></summary>

Para copiar, editar e apagar arquivos no dia a dia: faz o mesmo trabalho. Os drivers comerciais são mais rápidos (rodam no kernel) e têm suporte. O NTFS Driver usa o ntfs-3g, o driver NTFS de código aberto padrão no Linux há mais de 15 anos.
</details>

<details>
<summary><b>Ele formata ou apaga meu disco?</b></summary>

Não. O NTFS Driver nunca formata, repara ou reescreve um volume. Ele apenas monta com permissão de escrita.
</details>

<details>
<summary><b>Por que um disco continua somente leitura?</b></summary>

Normalmente porque o Windows o deixou hibernado (Inicialização Rápida) ou não o desmontou corretamente. Desligue o Windows por completo ou rode `chkdsk /f` no disco pelo Windows. Veja [Solução de problemas](docs/TROUBLESHOOTING.md).
</details>

<details>
<summary><b>Funciona em Mac Intel e macOS mais antigo?</b></summary>

Sim, macOS 14 Sonoma ou posterior, em Apple Silicon ou Intel. Antes do macOS 26, o macFUSE usa a extensão de kernel, que no Apple Silicon exige permitir extensões de desenvolvedores identificados no modo de Recuperação.
</details>

<details>
<summary><b>Onde ficam os registros (logs)?</b></summary>

`/var/log/ntfsdriver.log` (também em Ajustes › Registro).
</details>

## Licença

[MIT](LICENSE) © 2026 pranderson — fornecido **como está, sem garantia**.

ntfs-3g (GPL) e macFUSE (licença própria) são projetos de terceiros, instalados separadamente e não distribuídos aqui — veja [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
Este projeto não tem vínculo com Microsoft, Paragon Software, Tuxera ou macFUSE.
