## Summary

<!-- Briefly describe the changes in this PR -->

---

## For Task PRs

<!-- Delete this section if your PR doesn't add/modify tasks in src/tasks/ -->

**Task path**: `src/tasks/<network>/<task-name>`

**Tenderly simulation link**: <!-- paste your Tenderly link here -->

### Simulation Checklist

> These boxes must be checked before your PR can be merged.

- [ ] I have run a Tenderly simulation for this task
- [ ] I have reviewed and understand all state changes in the simulation
- [ ] I have verified that every state change reflects the **exact expected value** (e.g., if setting an `absolutePrestate`, confirm the precise `bytes32` hash matches expectations)
- [ ] All state changes match the expected behavior documented in `REVIEWERS.md`
- [ ] I can explain every state diff to reviewers and signers

### Task Checklist

- [ ] `README.md` is complete with accurate task description
- [ ] `VALIDATION.md` describes the task for signers with correct domain/message hashes
- [ ] `REVIEWERS.md` documents the task inputs, calldata and expected state changes
- [ ] Task status is set appropriately
- [ ] All TODOs in generated files have been addressed

---

## Additional context

<!-- Any additional notes, risks, or considerations for reviewers -->
