/** What a failure says, as one line of text: an error's message, anything else as it prints. */
export const reasonOf = (failure: unknown) => (failure instanceof Error ? failure.message : String(failure))

/** Why `program` failed, as it ran: the error it printed, else its exit code; none when it exited well. */
export const exitFailure = (program: string, exitCode: number, stderr: string) =>
  exitCode === 0 ? undefined : stderr.trim() || `${program}: exit ${exitCode}`
