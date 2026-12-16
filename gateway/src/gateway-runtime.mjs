import { gatewayDeployment, gatewayEnvironmentHeader, matchesGatewayEnvironment, sameGatewayDeployment } from "./gateway-deployment.mjs";
import { bindGatewayDeployment } from "./gateway-deployment-storage.mjs";
import { AvatarReportReviewCoordinator } from "./avatar-report-review-coordinator.mjs";
import { AvatarReportReviewState, AvatarReportReviewError } from "./avatar-report-review-state.mjs";
import { avatarReportReviewers, avatarReportReviewPaths, avatarReportReviewHeaders, avatarReportReviewInput, avatarReportReviewReadInput, avatarReportReviewAdmission, avatarReportReviewDeadline, avatarReportReviewEdgeResponse } from "./avatar-report-review-http.mjs";
import { AppleClientSecret, AppleOAuthClient } from "./apple-oauth.mjs";
import { ApplePublicKeySource, base64URLBytes } from "./apple-public-keys.mjs";
import { createPublicKey } from "node:crypto";
import { AppleIdentityTokenVerifier } from "./apple-identity.mjs";
import { AuthenticationState } from "./authentication-state.mjs";
import { AppleLoginCoordinator } from "./apple-login.mjs";
import { RefreshCredentialVault } from "./refresh-credential-vault.mjs";
import { RenewalProofs } from "./renewal-proofs.mjs";
import { SessionRenewalCoordinator } from "./session-renewal.mjs";
import { SessionResetCoordinator } from "./session-reset.mjs";
import { AccountDeletionState } from "./account-deletion-state.mjs";
import { AccountDeletionCoordinator, AccountDeletionProcessor } from "./account-deletion.mjs";
import { GatewayLimits, edgeBudgetHash } from "./gateway-limits.mjs";
import { GatewayMaintenance } from "./gateway-maintenance.mjs";
import { MaintenanceProviderWork } from "./gateway-maintenance-control.mjs";
import { CloudKitPublicRetentionProcessor } from "./public-retention-processor.mjs";
import { createGatewayHTTPHandler, inspectGatewayRequest, gatewayFailure, gatewayJSON } from "./gateway-http.mjs";
import { CloudKitPublicClient } from "./cloudkit-public-client.mjs";
import { PublicRecordRegistry } from "./public-record-registry.mjs";
import { CloudKitPublicRepository } from "./public-record-repository.mjs";
import { PublicRegistryCheckpoint } from "./public-registry-checkpoint.mjs";
import { CommunityState } from "./community-state.mjs";
import { gatewayCheckpointName, gatewayAuthorityName, defaultGatewayAuthorityName } from "./gateway-trial-scope.mjs";
import { CommunityCoordinator } from "./community-coordinator.mjs";
import { AvatarPolicyState } from "./avatar-policy-state.mjs";
import { CommunityAvatarReferences } from "./community-avatar-references.mjs";
import { AvatarReadError, CloudKitAvatarReader } from "./cloudkit-avatar-reader.mjs";
import { avatarReadPath, avatarReadInputLimit, avatarDownloadHosts, avatarHTTPDeadline, avatarEdgeResponse, avatarEdgeErrorResponse } from "./gateway-avatar-http.mjs";
import { AvatarReceiptVault } from "./avatar-receipt-vault.mjs";
import { CloudKitAvatarAssets } from "./cloudkit-avatar-assets.mjs";
import { CloudKitAvatarRepository } from "./cloudkit-avatar-repository.mjs";
import { AvatarPublicationCoordinator } from "./avatar-publication-coordinator.mjs";
import { avatarMutationPaths, avatarIntentHeader, avatarMutationHeaders, avatarMutationDeadline,
  avatarMutationAdmission, avatarMutationEdgeResponse, avatarMutationBody } from "./avatar-upload-http.mjs";
import { AvatarReviewCoordinator } from "./avatar-review-coordinator.mjs";
import { CloudKitAvatarOwnerPreview } from "./cloudkit-avatar-owner-preview.mjs";
import { avatarOwnerPreviewPath, avatarOwnerPreviewHeaders, avatarOwnerPreviewInput, avatarOwnerPreviewAdmission, avatarOwnerPreviewEdgeResponse, avatarOwnerPreviewError } from "./avatar-owner-preview-http.mjs";
import { AvatarReviewReceipts } from "./avatar-review-state.mjs";
import { avatarReviewers, avatarReviewPaths, avatarReviewHeaders, avatarReviewAdmission, avatarReviewDeadline, avatarReviewEdgeResponse } from "./avatar-review-http.mjs";

import { CommunityReportReview } from "./community-report-review.mjs";
import { CommunityReportReviewState, CommunityReportReviewError } from "./community-report-review-state.mjs";
import { reportReviewers, reportReviewPaths, reportReviewHeaders, reportReviewInput, reportReviewReadInput,
  reportReviewAdmission, reportReviewDeadline, reportReviewEdgeResponse } from "./report-review-http.mjs";

import { AvatarReportCoordinator } from "./avatar-report-coordinator.mjs";
import { AvatarReportError } from "./avatar-report-domain.mjs";
import { avatarReportPaths, avatarReportAdmission, avatarReportDeadline, avatarReportHeaders, avatarReportReadInput,
  avatarReportInput, avatarReportEdgeResponse, avatarReportHTTPError } from "./avatar-report-http.mjs";

import { sqlTableCount } from "./sqlite-schema.mjs";
import { createDevelopmentMapPresence, createProductionMapTest } from "./development-map-presence.mjs";

export const authorityName = defaultGatewayAuthorityName;
/** Object identity is a trusted deployment boundary, including before SQL initialization/alarms. */
export function isGatewayAuthorityObject(env, objectID) {
  try { return objectID.toString() === env.COMMUNITY_AUTHORITY.idFromName(gatewayAuthorityName(env)).toString(); }
  catch { return false; }
}
export function activeGatewayConfiguration(env, now = Date.now()) {
  let checkpointName, scopedAuthorityName, deployment;
  try { deployment = gatewayDeployment(env); checkpointName = gatewayCheckpointName(env); scopedAuthorityName = gatewayAuthorityName(env); } catch { return null; }
  if (!Number.isSafeInteger(now) || now < 0 || env.GATEWAY_ENABLED !== "1" || env.GATEWAY_ENVIRONMENT !== deployment.environment ||
      env.CLOUDKIT_CONTAINER !== "iCloud.mpvEcho.Echo" || env.CLOUDKIT_ENVIRONMENT !== deployment.environment ||
      !["0", "1"].includes(env.ACCOUNT_DELETION_ENABLED) ||
      !["0", "1"].includes(env.PUBLIC_RECORDS_ENABLED ?? "0") ||
      !["0", "1"].includes(env.PUBLIC_RETENTION_ENABLED ?? "0") ||
      env.PUBLIC_RETENTION_ENABLED === "1" && env.PUBLIC_RECORDS_ENABLED !== "1" ||
      !["0", "1"].includes(env.COMMUNITY_ENABLED ?? "0") ||
      !["0", "1"].includes(env.AVATAR_READ_ENABLED ?? "0") ||
      !["0", "1"].includes(env.AVATAR_OWNER_PREVIEW_ENABLED ?? "0") ||
      env.AVATAR_OWNER_PREVIEW_ENABLED === "1" && env.COMMUNITY_ENABLED !== "1" ||
      !["0", "1"].includes(env.AVATAR_UPLOAD_ENABLED ?? "0") ||
      !["0", "1"].includes(env.AVATAR_REVIEW_ENABLED ?? "0") ||
      !["0", "1"].includes(env.AVATAR_REPORT_CANCEL_ENABLED ?? "0") ||
      env.AVATAR_REPORT_CANCEL_ENABLED === "1" && env.AVATAR_REPORT_ENABLED !== "1" ||
      !["0", "1"].includes(env.AVATAR_REPORT_ENABLED ?? "0") ||
      env.AVATAR_REPORT_ENABLED === "1" && env.COMMUNITY_ENABLED !== "1" ||
      !["0", "1"].includes(env.AVATAR_REPORT_REVIEW_ENABLED ?? "0") ||
      env.AVATAR_REPORT_REVIEW_ENABLED === "1" && env.COMMUNITY_ENABLED !== "1" ||
      !["0", "1"].includes(env.REPORT_REVIEW_ENABLED ?? "0") ||
      env.REPORT_REVIEW_ENABLED === "1" && env.COMMUNITY_ENABLED !== "1" ||
      env.AVATAR_REVIEW_ENABLED === "1" && env.COMMUNITY_ENABLED !== "1" ||
      env.AVATAR_UPLOAD_ENABLED === "1" && env.COMMUNITY_ENABLED !== "1" ||
      env.AVATAR_READ_ENABLED === "1" && env.COMMUNITY_ENABLED !== "1" ||
      env.COMMUNITY_ENABLED === "1" && env.PUBLIC_RECORDS_ENABLED !== "1" ||
      env.PUBLIC_RECORDS_ENABLED === "1" && env.ACCOUNT_DELETION_ENABLED !== "1" ||
      deployment.mode === "application" && env.PUBLIC_RECORDS_ENABLED !== "1") return null;
  let deadline = null;
  if (deployment.mode === "development") {
    if (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{3})?Z$/.test(env.GATEWAY_EXPIRES_AT ?? "")) return null;
    deadline = Date.parse(env.GATEWAY_EXPIRES_AT);
    if (!Number.isSafeInteger(deadline) || deadline <= now || deadline > now + 7 * 86400000) return null;
    const canonical = new Date(deadline).toISOString();
    if (env.GATEWAY_EXPIRES_AT !== canonical && env.GATEWAY_EXPIRES_AT !== canonical.replace(".000Z", "Z")) return null;
  }
  let hosts = Object.freeze([]), uploadHosts = Object.freeze([]), reviewers, reportOperators, avatarReportOperators;
  try {
    reviewers = avatarReviewers(env.AVATAR_REVIEWER_IDS_JSON);
    reportOperators = reportReviewers(env.REPORT_REVIEWER_IDS_JSON);
    avatarReportOperators = avatarReportReviewers(env.AVATAR_REPORT_REVIEWER_IDS_JSON);
    if (env.AVATAR_REPORT_REVIEW_ENABLED === "1" && avatarReportOperators.length === 0) return null;
    if (env.REPORT_REVIEW_ENABLED === "1" && reportOperators.length === 0) return null;
    if (env.AVATAR_REVIEW_ENABLED === "1" && reviewers.length === 0) return null;
    if (env.AVATAR_READ_ENABLED === "1" || env.AVATAR_REVIEW_ENABLED === "1" || env.AVATAR_OWNER_PREVIEW_ENABLED === "1" || env.AVATAR_REPORT_REVIEW_ENABLED === "1") hosts = avatarDownloadHosts(env.AVATAR_DOWNLOAD_HOSTS_JSON);
    if (env.AVATAR_UPLOAD_ENABLED === "1") uploadHosts = avatarDownloadHosts(env.AVATAR_UPLOAD_HOSTS_JSON);
  } catch { return null; }
  return Object.freeze({ mode: deployment.mode, environment: deployment.environment, deadline, checkpointName, authorityName: scopedAuthorityName, avatarReportReviewEnabled: env.AVATAR_REPORT_REVIEW_ENABLED === "1", avatarReportReviewers: avatarReportOperators, avatarReportCancelEnabled: env.AVATAR_REPORT_CANCEL_ENABLED === "1", avatarReportEnabled: env.AVATAR_REPORT_ENABLED === "1", reportReviewEnabled: env.REPORT_REVIEW_ENABLED === "1", reportReviewers: reportOperators, avatarOwnerPreviewEnabled: env.AVATAR_OWNER_PREVIEW_ENABLED === "1", avatarReviewEnabled: env.AVATAR_REVIEW_ENABLED === "1", avatarReviewers: reviewers, avatarReadEnabled: env.AVATAR_READ_ENABLED === "1", avatarDownloadHosts: hosts,
    avatarUploadEnabled: env.AVATAR_UPLOAD_ENABLED === "1", avatarUploadHosts: uploadHosts, deletionEnabled: env.ACCOUNT_DELETION_ENABLED === "1",
    publicRecordsEnabled: env.PUBLIC_RECORDS_ENABLED === "1", retentionEnabled: env.PUBLIC_RETENTION_ENABLED === "1", communityEnabled: env.COMMUNITY_ENABLED === "1" });
}
function keyMap(json) {
  if (typeof json !== "string" || json.length > 2048) throw new Error();
  const value = JSON.parse(json);
  if (!value || typeof value !== "object" || Array.isArray(value) || Object.keys(value).length < 1 || Object.keys(value).length > 3) throw new Error();
  return value;
}
function hasRegistryCheckpoint(storage) {
  return sqlTableCount(storage, ["public_registry_checkpoint_v1"]) === 1 &&
    storage.sql.exec("SELECT singleton FROM public_registry_checkpoint_v1 WHERE singleton=1").toArray().length > 0;
}

/** Concrete composition for an explicitly configured deployment. No fake Apple exchange, key or data-erasure fallback. */
export function createGatewayRuntime(storage, env, { clock = Date.now, fetchImplementation = (request, options) => fetch(request, options), erasePublicDataBatch, avatarNormalizerFactory } = {}) {
  try {
    const config = activeGatewayConfiguration(env, clock());
    if (!config || (config.deletionEnabled && !config.publicRecordsEnabled && typeof erasePublicDataBatch !== "function")) throw new Error();
    const currentConfiguration = () => {
      const active = activeGatewayConfiguration(env, clock());
      return sameGatewayDeployment(active, config) ? active : null;
    };
    if (!config.publicRecordsEnabled && hasRegistryCheckpoint(storage)) throw new Error();
    if (config.publicRecordsEnabled && createPublicKey(env.CLOUDKIT_PRIVATE_KEY).export({ type: "spki", format: "der" })
      .equals(createPublicKey(env.APPLE_SIGNIN_PRIVATE_KEY).export({ type: "spki", format: "der" }))) throw new Error();
    const refreshKeys = keyMap(env.REFRESH_KEYS_JSON), renewalKeys = keyMap(env.RENEWAL_KEYS_JSON);
    const allSecrets = [...Object.values(refreshKeys), ...Object.values(renewalKeys), env.REQUEST_BUDGET_KEY];
    if (new Set(allSecrets).size !== allSecrets.length || allSecrets.some(value => base64URLBytes(value, 32).length !== 32) ||
        (env.CLOUDKIT_PRIVATE_KEY !== undefined && env.CLOUDKIT_PRIVATE_KEY === env.APPLE_SIGNIN_PRIVATE_KEY)) throw new Error();
    const credentialVault = new RefreshCredentialVault({ activeKeyID: env.REFRESH_ACTIVE_KEY_ID, keys: refreshKeys });
    const renewalProofs = new RenewalProofs({ activeKeyID: env.RENEWAL_ACTIVE_KEY_ID, keys: renewalKeys });
    const clientSecret = new AppleClientSecret({ privateKeyPEM: env.APPLE_SIGNIN_PRIVATE_KEY, keyID: env.APPLE_SIGNIN_KEY_ID, clock });
    let checkpoint;
    const guardedFetch = (request, options) => {
      const signal = options?.signal ?? request?.signal;
      if (signal?.aborted || !currentConfiguration() || !checkpoint && hasRegistryCheckpoint(storage)) throw new Error("Gateway is inactive.");
      return fetchImplementation(request, options);
    };
    const providerFetch = async (request, options) => {
      const signal = options?.signal ?? request?.signal;
      if (signal?.aborted) throw new Error("Gateway is inactive.");
      await checkpoint?.advance({ signal });
      return guardedFetch(request, { ...options, signal });
    };
    const apple = new AppleOAuthClient({ clientSecret, fetchImplementation: providerFetch });
    const verifier = new AppleIdentityTokenVerifier({ keySource: new ApplePublicKeySource({ clock, fetchImplementation: providerFetch }), clock });
    bindGatewayDeployment(storage, env);
    const authentication = new AuthenticationState(storage, { clock, renewalProofs });
    let publicRecords, community, communityState, avatarReader, avatarPublication, avatarWithdrawal, avatarReview, avatarOwnerPreview, reportReview, avatarReports, avatarReportReview;
    let publicClient, retentionState, retentionProcessor;
    const isRetentionEnabled = () => currentConfiguration()?.retentionEnabled === true;
    const isAvatarReadEnabled = () => {
      const active = currentConfiguration();
      return active?.avatarReadEnabled === true && active.avatarDownloadHosts.join() === config.avatarDownloadHosts.join();
    };
    const isAvatarOwnerPreviewEnabled = () => {
      const active = currentConfiguration();
      return sameGatewayDeployment(active, config) && active.avatarOwnerPreviewEnabled === true && active.avatarDownloadHosts.join() === config.avatarDownloadHosts.join();
    };
    const isAvatarUploadEnabled = () => {
      const active = currentConfiguration();
      return active?.avatarUploadEnabled === true && active.avatarUploadHosts.join() === config.avatarUploadHosts.join();
    };
    const isAvatarReviewEnabled = () => {
      const active = currentConfiguration();
      return sameGatewayDeployment(active, config) && active.avatarReviewEnabled === true && active.avatarDownloadHosts.join() === config.avatarDownloadHosts.join()
        && active.avatarReviewers.join() === config.avatarReviewers.join();
    };
    const isAvatarReviewer = id => {
      if (!isAvatarReviewEnabled() || !config.avatarReviewers.includes(id)) return false;
      communityState.assertActive(id); return true;
    };
    const isAvatarReportCancelEnabled = () => currentConfiguration()?.avatarReportCancelEnabled === true;
    const isAvatarReportEnabled = () => currentConfiguration()?.avatarReportEnabled === true;
    const isReportReviewEnabled = () => {
      const active = currentConfiguration();
      return sameGatewayDeployment(active, config) && active.reportReviewEnabled === true && active.reportReviewers.join() === config.reportReviewers.join();
    };
    const isReportReviewer = id => {
      if (!isReportReviewEnabled() || !config.reportReviewers.includes(id)) return false;
      communityState.assertActive(id); return true;
    };
    const isAvatarReportReviewEnabled = () => {
      const active = currentConfiguration();
      return sameGatewayDeployment(active, config) && active.avatarReportReviewEnabled === true && active.avatarReportReviewers.join() === config.avatarReportReviewers.join() && active.avatarDownloadHosts.join() === config.avatarDownloadHosts.join();
    };
    const isAvatarReportReviewer = id => {
      if (!isAvatarReportReviewEnabled() || !config.avatarReportReviewers.includes(id)) return false;
      communityState.assertActive(id); return true;
    };
    const isAvatarWithdrawalEnabled = () => isAvatarReadEnabled() || isAvatarUploadEnabled() || isAvatarReviewEnabled() || isAvatarOwnerPreviewEnabled() || isAvatarReportEnabled() || isAvatarReportReviewEnabled();
    if (config.publicRecordsEnabled) {
      const registry = new PublicRecordRegistry(storage, { clock });
      const client = new CloudKitPublicClient({ container: env.CLOUDKIT_CONTAINER, environment: env.CLOUDKIT_ENVIRONMENT,
        checkpointName: config.checkpointName,
        keyID: env.CLOUDKIT_KEY_ID, privateKeyPEM: env.CLOUDKIT_PRIVATE_KEY, clock, fetchImplementation: guardedFetch,
        isEnabled: () => currentConfiguration()?.publicRecordsEnabled === true });
      checkpoint = new PublicRegistryCheckpoint({ registry, client });
      publicClient = client;
      if (config.retentionEnabled) {
        retentionState = registry;
        retentionProcessor = new CloudKitPublicRetentionProcessor({ registry, client, checkpoint, clock, isEnabled: isRetentionEnabled });
      }
      publicRecords = new CloudKitPublicRepository({ authentication, clock, registry, client, checkpoint });
      if (config.communityEnabled || sqlTableCount(storage, ["community_accounts_v1"])) communityState = new CommunityState(storage, { clock });
      const avatarPolicy = config.avatarReadEnabled || config.avatarUploadEnabled || config.avatarReviewEnabled || config.avatarOwnerPreviewEnabled || config.avatarReportEnabled || config.avatarReportReviewEnabled ? new AvatarPolicyState(storage, { registry, clock }) : undefined;
      if (avatarPolicy) avatarWithdrawal = new AvatarPublicationCoordinator({ state: avatarPolicy, authentication, communityState,
        profileRepository: publicRecords, checkpoint, isEnabled: isAvatarWithdrawalEnabled, withdrawalOnly: true });
      const avatarReferences = config.avatarReadEnabled ? new CommunityAvatarReferences({ avatarPolicy, communityState, clock, isEnabled: isAvatarReadEnabled }) : undefined;
      if (config.communityEnabled) community = new CommunityCoordinator({ state: communityState, authentication, repository: publicRecords, avatarReferences,
        developmentMap: config.environment === "production"
          ? createProductionMapTest({ configuration: config, manifest: env.PRODUCTION_MAP_TEST_JSON, client, clock })
          : createDevelopmentMapPresence({ configuration: config, manifest: env.DEVELOPMENT_MAP_PRESENCE_JSON, client, storage, clock }),
        clock, cursorSecret: env.REQUEST_BUDGET_KEY, phrasesJSON: env.COMMUNITY_BLOCKED_PHRASES_JSON ?? "[]", supportURL: env.COMMUNITY_SUPPORT_URL ?? "" });
      if (config.avatarReportEnabled) avatarReports = new AvatarReportCoordinator({ authentication, communityState, avatarPolicy,
        repository: publicRecords, registry, client, checkpoint, clock, isEnabled: isAvatarReportEnabled, canSubmit: isAvatarReadEnabled, canCancel: isAvatarReportCancelEnabled });
      if (config.avatarReportReviewEnabled) avatarReportReview = new AvatarReportReviewCoordinator({ authentication, communityState, avatarPolicy,
        repository: publicRecords, registry, client, checkpoint, reviews: new AvatarReportReviewState(storage, { clock }), clock,
        isEnabled: isAvatarReportReviewEnabled, isOperator: isAvatarReportReviewer, verifiedDownloadHosts: config.avatarDownloadHosts, fetchImplementation: guardedFetch });
      if (config.reportReviewEnabled) reportReview = new CommunityReportReview({ authentication, communityState, registry,
        repository: publicRecords, client, reviews: new CommunityReportReviewState(storage, { clock }), checkpoint,
        clock, isEnabled: isReportReviewEnabled, isOperator: isReportReviewer });
      if (config.avatarReadEnabled) avatarReader = new CloudKitAvatarReader({ authentication, communityState,
        avatarPolicy, profileRepository: publicRecords, registry, client, checkpoint,
        clock, isEnabled: isAvatarReadEnabled, verifiedDownloadHosts: config.avatarDownloadHosts, fetchImplementation: guardedFetch });
      if (config.avatarOwnerPreviewEnabled) avatarOwnerPreview = new CloudKitAvatarOwnerPreview({ authentication, communityState,
        avatarPolicy, registry, client, checkpoint, clock, isEnabled: isAvatarOwnerPreviewEnabled,
        verifiedDownloadHosts: config.avatarDownloadHosts, fetchImplementation: guardedFetch });
      if (config.avatarReviewEnabled) avatarReview = new AvatarReviewCoordinator({ authentication, communityState,
        avatarPolicy, receipts: new AvatarReviewReceipts(storage, { clock }), registry, client, checkpoint,
        clock, isEnabled: isAvatarReviewEnabled, isOperator: isAvatarReviewer,
        verifiedDownloadHosts: config.avatarDownloadHosts, fetchImplementation: guardedFetch });
      if (config.avatarUploadEnabled) {
        if (typeof avatarNormalizerFactory !== "function") throw new Error();
        const normalizer = avatarNormalizerFactory(isAvatarUploadEnabled);
        const assets = new CloudKitAvatarAssets({ container: env.CLOUDKIT_CONTAINER, environment: env.CLOUDKIT_ENVIRONMENT,
          keyID: env.CLOUDKIT_KEY_ID, privateKeyPEM: env.CLOUDKIT_PRIVATE_KEY, registry, checkpoint, clock,
          receiptVault: new AvatarReceiptVault({ activeKeyID: env.REFRESH_ACTIVE_KEY_ID, keys: refreshKeys }),
          verifiedUploadHosts: config.avatarUploadHosts, isEnabled: isAvatarUploadEnabled, fetchImplementation: guardedFetch });
        const avatars = new CloudKitAvatarRepository({ registry, checkpoint, assets, client, authentication, isEnabled: isAvatarUploadEnabled });
        avatarPublication = new AvatarPublicationCoordinator({ state: avatarPolicy, authentication, communityState, normalizer,
          avatarRepository: avatars, profileRepository: publicRecords, checkpoint, isEnabled: isAvatarUploadEnabled });
      }
    }
    const limits = new GatewayLimits(storage, { clock, mode: config.mode });
    const deletions = new AccountDeletionState(storage, { clock });
    const localMaintenance = new GatewayMaintenance(storage, { clock, limits, deletions });
    const afterCheckpoint = async action => {
      let result;
      try { result = await action(); }
      catch (error) { await checkpoint?.advance(); throw error; }
      await checkpoint?.advance(); return result;
    };
    const providerWork = new MaintenanceProviderWork(async () => {
      await checkpoint?.waitForPendingOperations();
      await publicClient?.waitForPendingOperations();
      await apple.waitForPendingOperations();
    });
    const retention = retentionProcessor ? {
      prepare: async () => { if (isRetentionEnabled()) await retentionState.backfillRetention(); },
      schedule: () => isRetentionEnabled() ? retentionState.retentionSchedule() : { dueAt: null, needsBackfill: false },
      step: options => providerWork.run(() => retentionProcessor.step(options)),
    } : undefined;
    const maintenance = {
      schedule: () => localMaintenance.schedule(),
      alarm: options => {
        const active = currentConfiguration();
        return localMaintenance.alarm({ processor: active?.deletionEnabled ? options?.processor : undefined,
          retention: active?.retentionEnabled ? retention : undefined,
          providerBusy: () => providerWork.isOccupied || retentionProcessor?.isOccupied === true || reportReview?.isOccupied === true || avatarReportReview?.isOccupied === true || avatarReports?.isOccupied === true });
      },
    };
    const login = new AppleLoginCoordinator({ state: authentication, verifier, credentialVault,
      exchangeAuthorizationCode: input => apple.exchangeAuthorizationCode(input) });
    const renewal = new SessionRenewalCoordinator({ state: authentication, verifier, credentialVault, appleClient: apple });
    const sessionReset = new SessionResetCoordinator({ state: authentication, verifier });
    const deletionCoordinator = new AccountDeletionCoordinator({ authenticationState: authentication, deletionState: deletions, verifier });
    const localProcessor = config.deletionEnabled ? new AccountDeletionProcessor({ deletionState: deletions, credentialVault,
      appleClient: apple, erasePublicDataBatch: publicRecords
        ? async context => {
          const receipt = await publicRecords.erasePublicDataBatch(context);
          if (!receipt.remaining && communityState) { await communityState.eraseOwner(context.accountID); await checkpoint.advance(); }
          return receipt;
        } : erasePublicDataBatch }) : undefined;
    const processor = localProcessor ? { step: deletionID => providerWork.run(async () => {
      if (currentConfiguration()?.deletionEnabled !== true) throw new Error("Gateway is inactive.");
      if (checkpoint) { await checkpoint.verify(); return afterCheckpoint(() => localProcessor.step(deletionID)); }
      return localProcessor.step(deletionID);
    }) } : undefined;
    const handle = createGatewayHTTPHandler({ authentication, login, renewal, sessionReset, deletions, deletionCoordinator,
      deletionEnabled: config.deletionEnabled, limits, scheduleMaintenance: () => maintenance.schedule(), checkpoint,
      avatarReader, isAvatarReadEnabled, avatarOwnerPreview, isAvatarOwnerPreviewEnabled,
      avatarPublication, isAvatarUploadEnabled, avatarWithdrawal, isAvatarWithdrawalEnabled,
      avatarReview, isAvatarReviewEnabled, isAvatarReviewer, avatarReports, isAvatarReportEnabled, isAvatarReportCancelEnabled, reportReview, isReportReviewEnabled, isReportReviewer, avatarReportReview, isAvatarReportReviewEnabled, isAvatarReportReviewer, clock,
      community, isCommunityEnabled: () => currentConfiguration()?.communityEnabled === true,
      isEnabled: () => currentConfiguration() !== null && (checkpoint !== undefined || !hasRegistryCheckpoint(storage)) });
    return Object.freeze({ handle, maintenance, processor, publicRecords });
  } catch { throw new Error("Gateway configuration is unavailable."); }
}

/** Local retention remains callable after activation expires or provider secrets have been removed. */
export function createGatewayLocalMaintenance(storage, { clock = Date.now, env } = {}) {
  if (env !== undefined) bindGatewayDeployment(storage, env, { initialize: gatewayDeployment(env).mode === "development" });
  const limits = new GatewayLimits(storage, { clock }), deletions = new AccountDeletionState(storage, { clock });
  return new GatewayMaintenance(storage, { clock, limits, deletions });
}

export function handleAuthorityRequest(request, { runtime, env, objectID, clock = Date.now } = {}) {
  try {
    const config = activeGatewayConfiguration(env, clock());
    if (!config || !runtime ||
        !isGatewayAuthorityObject(env, objectID) ||
        new URL(request.url).hostname !== "echoes-authority.internal" ||
        !/^[a-f0-9]{64}$/.test(request.headers.get("X-Echoes-Request-Budget") ?? "")) throw new Error();
    if (!matchesGatewayEnvironment(request, config)) return gatewayJSON({ error: "ENVIRONMENT_MISMATCH" }, 409);
    return runtime.handle(request, request.headers.get("X-Echoes-Request-Budget"));
  } catch { return gatewayJSON({ error: "GATEWAY_DISABLED" }, 503); }
}

/** Thin public edge: only this boundary reads the platform client IP. All accounts use one private authority. */
const claimReportReviewEdge = reportReviewAdmission();
async function forwardReportReview(request, env, config, path, clock) {
  if (!config.reportReviewEnabled) return gatewayJSON({ error: "FEATURE_DISABLED" }, 503);
  const admission = claimReportReviewEdge(), deadline = reportReviewDeadline(request.signal, 15000);
  let forwarded, response;
  const enabled = () => { const active = activeGatewayConfiguration(env, clock());
    return sameGatewayDeployment(active, config) && active.reportReviewEnabled === true && active.reportReviewers.join() === config.reportReviewers.join(); };
  const check = () => { deadline.check(); if (!enabled()) throw new CommunityReportReviewError(); };
  try {
    const action = reportReviewPaths.get(path), headers = reportReviewHeaders(request);
    const input = reportReviewInput(action, await reportReviewReadInput(request, headers, deadline, admission)); check();
    if (!request.cf || typeof request.cf.colo !== "string" || !/^[A-Z]{3}$/.test(request.cf.colo)) throw new Error();
    const budget = edgeBudgetHash(request.headers.get("CF-Connecting-IP"), env.REQUEST_BUDGET_KEY, clock());
    const body = new TextEncoder().encode(JSON.stringify(input));
    forwarded = new Request("https://echoes-authority.internal" + path, { method: "POST", redirect: "manual", signal: deadline.signal,
      headers: { "Content-Type": "application/json", "Content-Length": String(body.byteLength), Authorization: "Bearer " + headers.accessToken,
        "X-Echoes-Request-Budget": budget, [gatewayEnvironmentHeader]: config.environment }, body });
    const id = env.COMMUNITY_AUTHORITY.idFromName(config.authorityName);
    response = await admission.run(deadline, () => env.COMMUNITY_AUTHORITY.get(id).fetch(forwarded)); check();
    const result = await admission.run(deadline, () => reportReviewEdgeResponse(response, action, input, deadline, admission, clock));
    try { check(); return result; } catch (error) { admission.cancelBody(result.body); throw error; }
  } finally {
    for (const body of [request.body, forwarded?.body, response?.body]) if (body && !body.locked) admission.cancelBody(body);
    deadline.close(); admission.close();
  }
}
const claimAvatarReportReviewEdge = avatarReportReviewAdmission();
async function forwardAvatarReportReview(request, env, config, path, clock) {
  if (!config.avatarReportReviewEnabled) return gatewayJSON({ error: "FEATURE_DISABLED" }, 503);
  const admission = claimAvatarReportReviewEdge(), deadline = avatarReportReviewDeadline(request.signal, 15000);
  let forwarded, response;
  const enabled = () => { const active = activeGatewayConfiguration(env, clock());
    return sameGatewayDeployment(active, config) && active.avatarReportReviewEnabled === true && active.avatarReportReviewers.join() === config.avatarReportReviewers.join() && active.avatarDownloadHosts.join() === config.avatarDownloadHosts.join(); };
  const check = () => { deadline.check(); if (!enabled()) throw new AvatarReportReviewError(); };
  try {
    const action = avatarReportReviewPaths.get(path), headers = avatarReportReviewHeaders(request);
    const input = avatarReportReviewInput(action, await avatarReportReviewReadInput(request, headers, deadline, admission)); check();
    if (!request.cf || typeof request.cf.colo !== "string" || !/^[A-Z]{3}$/.test(request.cf.colo)) throw new Error();
    const budget = edgeBudgetHash(request.headers.get("CF-Connecting-IP"), env.REQUEST_BUDGET_KEY, clock());
    const body = new TextEncoder().encode(JSON.stringify(input));
    forwarded = new Request("https://echoes-authority.internal" + path, { method: "POST", redirect: "manual", signal: deadline.signal,
      headers: { "Content-Type": "application/json", "Content-Length": String(body.byteLength), Authorization: "Bearer " + headers.accessToken,
        "X-Echoes-Request-Budget": budget, [gatewayEnvironmentHeader]: config.environment }, body });
    const id = env.COMMUNITY_AUTHORITY.idFromName(config.authorityName);
    response = await admission.run(deadline, () => env.COMMUNITY_AUTHORITY.get(id).fetch(forwarded)); check();
    const result = await admission.run(deadline, () => avatarReportReviewEdgeResponse(response, action, input, deadline, admission, clock));
    try { check(); return result; } catch (error) { admission.cancelBody(result.body); throw error; }
  } finally {
    for (const body of [request.body, forwarded?.body, response?.body]) if (body && !body.locked) admission.cancelBody(body);
    deadline.close(); admission.close();
  }
}
const claimPhotoReportEdge = avatarReportAdmission();
async function forwardAvatarReport(request, env, config, path, clock) {
  const action = avatarReportPaths.get(path);
  if (!config.avatarReportEnabled || action === "submit" && !config.avatarReadEnabled || action === "cancel" && !config.avatarReportCancelEnabled) return gatewayJSON({ error: "FEATURE_DISABLED" }, 503);
  let admission, deadline, forwarded, response;
  const check = () => {
    deadline.check(); const active = activeGatewayConfiguration(env, clock());
    if (!sameGatewayDeployment(active, config) || active.avatarReportEnabled !== true || action === "cancel" && active.avatarReportCancelEnabled !== true || action === "submit" && (active.avatarReadEnabled !== true || active.avatarDownloadHosts.join() !== config.avatarDownloadHosts.join())) throw new AvatarReportError();
  };
  try {
    admission = claimPhotoReportEdge(); deadline = avatarReportDeadline(request.signal, 15000);
    const headers = avatarReportHeaders(request);
    const input = avatarReportInput(action, await avatarReportReadInput(request, headers, deadline, admission)); check();
    if (!request.cf || typeof request.cf.colo !== "string" || !/^[A-Z]{3}$/.test(request.cf.colo)) throw new Error();
    const budget = edgeBudgetHash(request.headers.get("CF-Connecting-IP"), env.REQUEST_BUDGET_KEY, clock());
    const body = new TextEncoder().encode(JSON.stringify(input));
    forwarded = new Request("https://echoes-authority.internal" + path, { method: "POST", redirect: "manual", signal: deadline.signal,
      headers: { "Content-Type": "application/json", "Content-Length": String(body.byteLength), Authorization: "Bearer " + headers.accessToken,
        "X-Echoes-Request-Budget": budget, [gatewayEnvironmentHeader]: config.environment }, body });
    const id = env.COMMUNITY_AUTHORITY.idFromName(config.authorityName);
    response = await admission.run(deadline, () => env.COMMUNITY_AUTHORITY.get(id).fetch(forwarded)); check();
    const result = await admission.run(deadline, () => avatarReportEdgeResponse(response, action, input, deadline, admission));
    try { check(); return result; } catch (error) { admission.cancelBody(result.body); throw error; }
  } catch (error) { throw avatarReportHTTPError(error); }
  finally {
    for (const body of [request.body, forwarded?.body, response?.body]) if (body && !body.locked) admission?.cancelBody(body);
    deadline?.close(); admission?.close();
  }
}
const claimAvatarMutationEdge = avatarMutationAdmission();
const claimAvatarReviewEdge = avatarReviewAdmission();
const claimAvatarOwnerPreviewEdge = avatarOwnerPreviewAdmission();
export async function forwardGatewayRequest(request, env, { clock = Date.now } = {}) {
  let avatarDeadline, mutationDeadline, mutationAdmission, reviewDeadline, reviewAdmission, reviewAction, reviewRequest, previewDeadline, previewAdmission, previewBytes, previewSelection, previewRequest, isPreview = false;
  try {
    const { path } = inspectGatewayRequest(request);
    if (path === "/health") return gatewayJSON({ status: "ok", mode: env.GATEWAY_MODE === "application" ? "application-gateway" : "development-gateway" });
    const config = activeGatewayConfiguration(env, clock());
    if (!config) return gatewayJSON({ error: "GATEWAY_DISABLED" }, 503);
    if (!matchesGatewayEnvironment(request, config)) return gatewayJSON({ error: "ENVIRONMENT_MISMATCH" }, 409);
    if (avatarReportPaths.has(path)) return await forwardAvatarReport(request, env, config, path, clock);
    if (avatarReportReviewPaths.has(path)) return await forwardAvatarReportReview(request, env, config, path, clock);
    if (reportReviewPaths.has(path)) return await forwardReportReview(request, env, config, path, clock);
    const preview = isPreview = path === avatarOwnerPreviewPath;
    if (preview) {
      if (!config.avatarOwnerPreviewEnabled) return gatewayJSON({ error: "FEATURE_DISABLED" }, 503);
      const headers = avatarOwnerPreviewHeaders(request); previewAdmission = claimAvatarOwnerPreviewEdge();
      previewDeadline = avatarHTTPDeadline(request.signal, 15000);
      previewBytes = await previewAdmission.run(previewDeadline, () => avatarMutationBody(request, headers, previewDeadline.signal));
      try { previewSelection = avatarOwnerPreviewInput(JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(previewBytes))); }
      catch { throw new AvatarReadError("AVATAR_READ_INPUT"); }
    }
    reviewAction = avatarReviewPaths.get(path);
    if (reviewAction) {
      if (!config.avatarReviewEnabled) return gatewayJSON({ error: "FEATURE_DISABLED" }, 503);
      avatarReviewHeaders(request); reviewAdmission = claimAvatarReviewEdge();
      reviewDeadline = avatarReviewDeadline(request.signal, 15000);
    }
    const avatar = path === avatarReadPath;
    const mutation = avatarMutationPaths.get(path);
    const withdrawal = mutation === "status" || mutation === "clear";
    if (mutation) {
      if (!(config.avatarUploadEnabled || withdrawal && (config.avatarReadEnabled || config.avatarReviewEnabled || config.avatarOwnerPreviewEnabled || config.avatarReportEnabled))) return gatewayJSON({ error: "FEATURE_DISABLED" }, 503);
      avatarMutationHeaders(request, mutation);
      mutationAdmission = claimAvatarMutationEdge(mutation);
      mutationDeadline = avatarMutationDeadline(request.signal, 25000);
    }
    if (avatar && !config.avatarReadEnabled) return gatewayJSON({ error: "FEATURE_DISABLED" }, 503);
    if (avatar) {
      const length = request.headers.get("Content-Length");
      if (length !== null && (!/^\d{1,7}$/.test(length) || Number(length) > avatarReadInputLimit)) return gatewayJSON({ error: "BODY_TOO_LARGE" }, 413);
      avatarDeadline = avatarHTTPDeadline(request.signal, 15000);
    }
    if (!request.cf || typeof request.cf.colo !== "string" || !/^[A-Z]{3}$/.test(request.cf.colo)) throw new Error();
    const budget = edgeBudgetHash(request.headers.get("CF-Connecting-IP"), env.REQUEST_BUDGET_KEY, clock());
    const headers = new Headers();
    for (const name of ["Content-Type", "Content-Length", "Content-Encoding", "Authorization"]) {
      if (request.headers.has(name)) headers.set(name, request.headers.get(name));
    }
    if (mutation === "upload") headers.set(avatarIntentHeader, request.headers.get(avatarIntentHeader));
    headers.set("X-Echoes-Request-Budget", budget);
    headers.set(gatewayEnvironmentHeader, config.environment);
    const forwarded = new Request("https://echoes-authority.internal" + path, {
      method: request.method, headers, body: preview ? previewBytes : request.body, redirect: "manual", duplex: "half",
      ...(avatar || mutation || reviewAction || preview ? { signal: avatarDeadline?.signal ?? mutationDeadline?.signal ?? reviewDeadline?.signal ?? previewDeadline.signal } : {}),
    });
    if (reviewAction) reviewRequest = forwarded;
    if (preview) previewRequest = forwarded;
    const id = env.COMMUNITY_AUTHORITY.idFromName(config.authorityName);
    const fetchAuthority = () => {
      if (!sameGatewayDeployment(activeGatewayConfiguration(env, clock()), config)) throw new Error();
      return env.COMMUNITY_AUTHORITY.get(id).fetch(forwarded);
    };
    const response = preview ? await previewAdmission.run(previewDeadline, fetchAuthority) : reviewAction ? await reviewAdmission.run(reviewDeadline, fetchAuthority) : mutation ? await mutationAdmission.run(mutationDeadline, fetchAuthority) : avatar ? await avatarDeadline.run(fetchAuthority) : await fetchAuthority();
    if (!sameGatewayDeployment(activeGatewayConfiguration(env, clock()), config)) {
      void response?.body?.cancel().catch(() => {});
      return gatewayJSON({ error: "GATEWAY_DISABLED" }, 503);
    }
    if (preview) {
      const enabled = () => { const active = activeGatewayConfiguration(env, clock());
        return sameGatewayDeployment(active, config) && active.avatarOwnerPreviewEnabled === true && active.avatarDownloadHosts.join() === config.avatarDownloadHosts.join(); };
      if (!enabled()) { void response?.body?.cancel().catch(() => {}); return gatewayJSON({ error: "FEATURE_DISABLED" }, 503); }
      const result = await previewAdmission.run(previewDeadline, () => avatarOwnerPreviewEdgeResponse(response, previewDeadline, { selection: previewSelection }));
      if (!enabled()) { void result.body?.cancel().catch(() => {}); return gatewayJSON({ error: "FEATURE_DISABLED" }, 503); }
      previewDeadline.check(); return result;
    }
    if (reviewAction) {
      const enabled = () => {
        const active = activeGatewayConfiguration(env, clock());
        return sameGatewayDeployment(active, config) && active.avatarReviewEnabled === true && active.avatarDownloadHosts.join() === config.avatarDownloadHosts.join()
          && active.avatarReviewers.join() === config.avatarReviewers.join();
      };
      if (!enabled()) { void response?.body?.cancel().catch(() => {}); return gatewayJSON({ error: "FEATURE_DISABLED" }, 503); }
      const result = await reviewAdmission.run(reviewDeadline, () => avatarReviewEdgeResponse(response, reviewAction, reviewDeadline, clock));
      if (!enabled()) { void result.body?.cancel().catch(() => {}); return gatewayJSON({ error: "FEATURE_DISABLED" }, 503); }
      reviewDeadline.check(); return result;
    }
    if (mutation) {
      const enabled = () => {
        const current = activeGatewayConfiguration(env, clock());
        if (!sameGatewayDeployment(current, config)) return false;
        return current?.avatarUploadEnabled && current.avatarUploadHosts.join() === config.avatarUploadHosts.join() ||
          withdrawal && current?.avatarReadEnabled && current.avatarDownloadHosts.join() === config.avatarDownloadHosts.join() ||
          withdrawal && current?.avatarOwnerPreviewEnabled && current.avatarDownloadHosts.join() === config.avatarDownloadHosts.join() ||
          withdrawal && current?.avatarReviewEnabled && current.avatarDownloadHosts.join() === config.avatarDownloadHosts.join()
            && current.avatarReviewers.join() === config.avatarReviewers.join();
      };
      if (!enabled()) { void response?.body?.cancel().catch(() => {}); return gatewayJSON({ error: "FEATURE_DISABLED" }, 503); }
      const result = await mutationAdmission.run(mutationDeadline, () => avatarMutationEdgeResponse(response, mutationDeadline));
      if (!enabled()) { void result.body?.cancel().catch(() => {}); return gatewayJSON({ error: "FEATURE_DISABLED" }, 503); }
      mutationDeadline.check(); return result;
    }
    if (avatar) {
      const active = activeGatewayConfiguration(env, clock());
      if (!sameGatewayDeployment(active, config) || !active.avatarReadEnabled || active.avatarDownloadHosts.join() !== config.avatarDownloadHosts.join()) {
        void response?.body?.cancel().catch(() => {}); return gatewayJSON({ error: "FEATURE_DISABLED" }, 503);
      }
      {
        const result = [200, 204].includes(response?.status)
          ? await avatarEdgeResponse(response, avatarDeadline) : await avatarEdgeErrorResponse(response, avatarDeadline);
        const latest = activeGatewayConfiguration(env, clock());
        if (latest?.checkpointName !== config.checkpointName || !latest.avatarReadEnabled || latest.avatarDownloadHosts.join() !== config.avatarDownloadHosts.join()) {
          void result.body?.cancel().catch(() => {}); return gatewayJSON({ error: "FEATURE_DISABLED" }, 503);
        }
        avatarDeadline.check(); return result;
      }
    }
    if (!(response instanceof Response) || ![200, 202, 204, 400, 401, 403, 404, 405, 408, 409, 413, 415, 429, 503].includes(response.status) ||
        (response.status !== 204 && !/^application\/json(?:\s*;|$)/i.test(response.headers.get("Content-Type") ?? ""))) throw new Error();
    const safe = new Headers({ "Cache-Control": "no-store", Pragma: "no-cache", "X-Content-Type-Options": "nosniff" });
    if (response.status !== 204) safe.set("Content-Type", "application/json");
    if (/^\d{1,6}$/.test(response.headers.get("Retry-After") ?? "")) safe.set("Retry-After", response.headers.get("Retry-After"));
    if (response.headers.get("Allow") === "POST") safe.set("Allow", "POST");
    return new Response(response.body, { status: response.status, headers: safe });
  } catch (error) { return gatewayFailure(isPreview ? avatarOwnerPreviewError(error) : error); }
  finally {
    previewBytes?.fill(0); previewDeadline?.close(); previewAdmission?.close();
    if (previewRequest?.body && !previewRequest.body.locked) void previewRequest.body.cancel().catch(() => {});
    if (previewDeadline && request.body && !request.body.locked) void request.body.cancel().catch(() => {});
    avatarDeadline?.close(); mutationDeadline?.close(); mutationAdmission?.close(); reviewDeadline?.close(); reviewAdmission?.close();
    if (reviewAction && request.body && !request.body.locked) void request.body.cancel().catch(() => {});
    if (reviewRequest?.body && !reviewRequest.body.locked) void reviewRequest.body.cancel().catch(() => {});
  }
}
