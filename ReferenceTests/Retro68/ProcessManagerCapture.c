/*
 * Captures the Process Manager's answers about the running processes,
 * writing "ProcessManager.txt" next to itself. It refuses to run if that
 * file is already there. Each line is a call and what it returned; the file
 * is flushed after every line.
 *
 * It records the program's own process serial number and information, the
 * list GetNextProcess walks, the front process, SameProcess on the special
 * serial numbers, and the errors for numbers that name no process. Values
 * that differ from run to run (the launch date, active time, sizes and
 * free memory) are recorded as whether they are zero, not as numbers.
 */
#include <Processes.h>
#include <Files.h>
#include <MacMemory.h>
#include <stdio.h>
#include <string.h>

/* Retro68's headers leave GetFrontProcess out; InterfaceLib has it. */
extern OSErr GetFrontProcess(ProcessSerialNumber *PSN);

static short out;

static void line(const char *text)
{
    long count = strlen(text);
    FSWrite(out, &count, text);
    count = 1;
    FSWrite(out, &count, "\r");
    FlushVol(0, 0);
}

static void psnText(char *text, const ProcessSerialNumber *psn)
{
    sprintf(text, "%08lX:%08lX", (unsigned long)psn->highLongOfPSN, (unsigned long)psn->lowLongOfPSN);
}

static void code(unsigned long value, char *text)
{
    text[0] = '\'';
    text[1] = (char)(value >> 24);
    text[2] = (char)(value >> 16);
    text[3] = (char)(value >> 8);
    text[4] = (char)value;
    text[5] = '\'';
    text[6] = 0;
}

static void information(const char *label, ProcessSerialNumber psn)
{
    char text[400], number[32], type[8], signature[8], launcher[32];
    Str255 name;
    FSSpec spec;
    ProcessInfoRec info;
    OSErr error;
    memset(&info, 0, sizeof info);
    memset(&spec, 0, sizeof spec);
    name[0] = 0;
    info.processInfoLength = sizeof info;
    info.processName = name;
    info.processAppSpec = &spec;
    error = GetProcessInformation(&psn, &info);
    psnText(number, &psn);
    if (error) {
        sprintf(text, "%s %s: GetProcessInformation -> %d", label, number, error);
        line(text);
        return;
    }
    code(info.processType, type);
    code(info.processSignature, signature);
    psnText(launcher, &info.processLauncher);
    sprintf(text, "%s %s: name \"%.*s\" type %s signature %s mode %08lX length %lu",
            label, number, name[0], (char *)name + 1, type, signature,
            (unsigned long)info.processMode, (unsigned long)info.processInfoLength);
    line(text);
    sprintf(text, "%s %s: location %s size %s free %s launcher %s launchDate %s activeTime %s",
            label, number, info.processLocation ? "set" : "nil", info.processSize ? "nonzero" : "zero",
            info.processFreeMem ? "nonzero" : "zero", launcher,
            info.processLaunchDate ? "nonzero" : "zero", info.processActiveTime ? "nonzero" : "zero");
    line(text);
    sprintf(text, "%s %s: spec vRefNum %s parID %s name \"%.*s\"", label, number,
            spec.vRefNum ? "set" : "zero", spec.parID ? "set" : "zero", spec.name[0], (char *)spec.name + 1);
    line(text);
}

static void same(const char *label, ProcessSerialNumber a, ProcessSerialNumber b)
{
    char text[160], first[32], second[32];
    Boolean result = 99;
    OSErr error = SameProcess(&a, &b, &result);
    psnText(first, &a);
    psnText(second, &b);
    sprintf(text, "SameProcess %s %s %s -> %d result %d", label, first, second, error, (int)result);
    line(text);
}

int main(void)
{
    ProcessSerialNumber self, psn, front, none, current, system, bogus;
    char text[200], number[32];
    OSErr error;
    int count = 0;
    short volume;
    Str255 name;
    FSSpec spec;
    ProcessInfoRec info;

    /* Created beside the program; refuse to overwrite an earlier capture. */
    error = FSOpen("\pProcessManager.txt", 0, &volume);
    if (error == noErr) {
        FSClose(volume);
        return 1;
    }
    error = Create("\pProcessManager.txt", 0, 'ttxt', 'TEXT');
    if (error != noErr) return 1;
    if (FSOpen("\pProcessManager.txt", 0, &out) != noErr) return 1;

    none.highLongOfPSN = 0;
    none.lowLongOfPSN = kNoProcess;
    system.highLongOfPSN = 0;
    system.lowLongOfPSN = kSystemProcess;
    current.highLongOfPSN = 0;
    current.lowLongOfPSN = kCurrentProcess;
    bogus.highLongOfPSN = 0x1234;
    bogus.lowLongOfPSN = 0x5678;

    error = GetCurrentProcess(&self);
    psnText(number, &self);
    sprintf(text, "GetCurrentProcess -> %d %s", error, number);
    line(text);
    information("self", self);

    error = GetFrontProcess(&front);
    psnText(number, &front);
    sprintf(text, "GetFrontProcess -> %d %s", error, number);
    line(text);
    same("self front", self, front);

    /* The list, in the order GetNextProcess gives it. */
    psn = none;
    for (;;) {
        ProcessSerialNumber next;
        error = GetNextProcess(&psn);
        psnText(number, &psn);
        sprintf(text, "GetNextProcess[%d] -> %d %s", count, error, number);
        line(text);
        if (error) break;
        next = psn;
        information("listed", next);
        if (++count > 64) break;
    }

    /* Special serial numbers. */
    information("kCurrentProcess", current);
    information("kSystemProcess", system);
    information("kNoProcess", none);
    information("bogus", bogus);
    same("self self", self, self);
    same("self kCurrentProcess", self, current);
    same("kCurrentProcess kCurrentProcess", current, current);
    same("self kSystemProcess", self, system);
    same("self kNoProcess", self, none);
    same("self bogus", self, bogus);
    same("bogus bogus", bogus, bogus);

    psn = bogus;
    error = GetNextProcess(&psn);
    psnText(number, &psn);
    sprintf(text, "GetNextProcess bogus -> %d %s", error, number);
    line(text);

    psn = current;
    error = GetNextProcess(&psn);
    psnText(number, &psn);
    sprintf(text, "GetNextProcess kCurrentProcess -> %d %s", error, number);
    line(text);

    /* A record too short, and one that asks for no name or spec. */
    memset(&info, 0, sizeof info);
    info.processInfoLength = sizeof info;
    error = GetProcessInformation(&self, &info);
    sprintf(text, "GetProcessInformation without name or spec -> %d length %lu", error,
            (unsigned long)info.processInfoLength);
    line(text);
    memset(&info, 0, sizeof info);
    memset(&spec, 0, sizeof spec);
    name[0] = 0;
    info.processInfoLength = 4;
    info.processName = name;
    info.processAppSpec = &spec;
    error = GetProcessInformation(&self, &info);
    sprintf(text, "GetProcessInformation with length 4 -> %d name %d", error, name[0]);
    line(text);

    error = SetFrontProcess(&self);
    sprintf(text, "SetFrontProcess self -> %d", error);
    line(text);
    error = SetFrontProcess(&bogus);
    sprintf(text, "SetFrontProcess bogus -> %d", error);
    line(text);
    error = GetFrontProcess(&front);
    psnText(number, &front);
    sprintf(text, "GetFrontProcess after -> %d %s", error, number);
    line(text);
    same("self front after", self, front);

    line("done");
    FSClose(out);
    FlushVol(0, 0);
    return 0;
}
